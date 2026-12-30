// droidloom-insets: tells Droidloom (Android windows) how much of its window
// the on-screen keyboard covers, with Denial's denial-insets-v1 protocol.
//
// Without it the keyboard (wvkbd, exclusive zone) shrinks the window, Android
// takes that for a new screen size and restarts the activities that do not
// handle it (Reddit's login): the text field loses the focus and the keyboard
// closes. With it the window keeps its size and Android gets the keyboard's
// height as its own IME inset, as on any phone.
//
// wvkbd asks "hyprctl kbdinset" (1: the focused window takes the inset) and
// then reserves no room. Kept apart from scrolloverview on purpose: unloading
// this one drops the protocol objects and Droidloom has to be restarted.

#include <algorithm>
#include <cmath>
#include <string>
#include <vector>

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/desktop/state/FocusState.hpp>
#include <hyprland/src/desktop/state/ViewState.hpp>
#include <hyprland/src/desktop/view/LayerSurface.hpp>
#include <hyprland/src/desktop/view/window/Window.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/protocols/core/Compositor.hpp>

extern "C" {
#include "denial-insets-v1-server.h"
}

namespace {
    constexpr const char* KEYBOARD = "wvkbd"; // the keyboard's layer namespace

    struct SInset {
        wl_resource*           res = nullptr;
        WP<CWLSurfaceResource> surface;
        uint32_t               sent = 0;
    };

    HANDLE                           g_handle = nullptr;
    wl_global*                       g_global = nullptr;
    std::vector<SInset>              g_insets;
    std::vector<wl_resource*>        g_others; // managers and system insets
    std::vector<CHyprSignalListener> g_listeners;
    SP<IPC::Socket1::SCommand>       g_cmd;

    // Rows of the focused window under the keyboard; `closing`: a layer on its way out.
    uint32_t covered(const PHLWINDOW& w, const PHLLS& closing) {
        if (!w || !w->mapped())
            return 0;
        const CBox B = w->geometricBox(Desktop::View::IGeometric::GEOMETRIC_GOAL);
        for (const auto& l : Desktop::viewState()->layers()) {
            if (!l || l == closing || l->m_namespace != KEYBOARD || !l->mapped())
                continue;
            const CBox K = l->m_geometry;
            if (K.h <= 0 || B.x >= K.x + K.w || K.x >= B.x + B.w || K.y >= B.y + B.h)
                continue;
            return (uint32_t)std::lround(std::clamp(B.y + B.h - K.y, 0.0, B.h));
        }
        return 0;
    }

    void update(const PHLLS& closing = nullptr) {
        if (g_insets.empty())
            return;
        const auto W    = Desktop::focusState()->window();
        const auto SURF = W ? W->resource() : nullptr;
        for (auto& i : g_insets) {
            const uint32_t H = SURF && i.surface.lock() == SURF ? covered(W, closing) : 0;
            if (H == i.sent)
                continue;
            i.sent = H;
            denial_keyboard_inset_v1_send_inset(i.res, H, 0);
        }
    }

    void destroyRequest(wl_client*, wl_resource* r) {
        wl_resource_destroy(r);
    }

    void insetGone(wl_resource* r) {
        std::erase_if(g_insets, [r](const auto& i) { return i.res == r; });
    }

    void otherGone(wl_resource* r) {
        std::erase(g_others, r);
    }

    const struct denial_keyboard_inset_v1_interface INSET_IMPL  = {.destroy = destroyRequest};
    const struct denial_system_insets_v1_interface  SYSTEM_IMPL = {.destroy = destroyRequest};

    void selfManaged(wl_client*, wl_resource*, wl_resource*) {
        ; // no bars over the windows here
    }

    void getKeyboardInset(wl_client* c, wl_resource* mgr, uint32_t id, wl_resource* surface) {
        const auto S = CWLSurfaceResource::fromResource(surface);
        if (S && std::ranges::any_of(g_insets, [&](const auto& i) { return i.surface.lock() == S; })) {
            wl_resource_post_error(mgr, DENIAL_INSETS_MANAGER_V1_ERROR_KEYBOARD_INSET_EXISTS, "the surface already has a keyboard inset");
            return;
        }
        auto* r = wl_resource_create(c, &denial_keyboard_inset_v1_interface, wl_resource_get_version(mgr), id);
        if (!r) {
            wl_client_post_no_memory(c);
            return;
        }
        wl_resource_set_implementation(r, &INSET_IMPL, nullptr, insetGone);
        g_insets.push_back({.res = r, .surface = S});
        denial_keyboard_inset_v1_send_inset(r, 0, 0);
        update();
    }

    void getSystemInsets(wl_client* c, wl_resource* mgr, uint32_t id, wl_resource*) {
        auto* r = wl_resource_create(c, &denial_system_insets_v1_interface, wl_resource_get_version(mgr), id);
        if (!r) {
            wl_client_post_no_memory(c);
            return;
        }
        wl_resource_set_implementation(r, &SYSTEM_IMPL, nullptr, otherGone);
        g_others.push_back(r);
        denial_system_insets_v1_send_insets(r, 0, 0);
    }

    const struct denial_insets_manager_v1_interface MANAGER_IMPL = {
        .set_self_managed   = selfManaged,
        .destroy            = destroyRequest,
        .get_keyboard_inset = getKeyboardInset,
        .get_system_insets  = getSystemInsets,
    };

    void bind(wl_client* c, void*, uint32_t version, uint32_t id) {
        auto* r = wl_resource_create(c, &denial_insets_manager_v1_interface, version, id);
        if (!r) {
            wl_client_post_no_memory(c);
            return;
        }
        wl_resource_set_implementation(r, &MANAGER_IMPL, nullptr, otherGone);
        g_others.push_back(r);
    }
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE handle) {
    g_handle = handle;
    if (std::string{__hyprland_api_get_hash()} != __hyprland_api_get_client_hash())
        throw std::runtime_error("[droidloom-insets] built for another Hyprland: run make");

    g_global = wl_global_create(g_pCompositor->m_wlDisplay, &denial_insets_manager_v1_interface, 3, nullptr, bind);
    if (!g_global)
        throw std::runtime_error("[droidloom-insets] no global");

    auto& E = Event::bus()->m_events;
    g_listeners.push_back(E.layer.opened.listen([](PHLLS) { update(); }));
    g_listeners.push_back(E.layer.closed.listen([](PHLLS l) { update(l); }));
    g_listeners.push_back(E.window.active.listen([](PHLWINDOW, Desktop::eFocusReason) { update(); }));
    // sizes that change without an event of their own (resize, dock, rotation)
    g_listeners.push_back(E.render.pre.listen([](PHLMONITOR) { update(); }));

    g_cmd = HyprlandAPI::registerHyprCtlCommand(g_handle,
                                                IPC::Socket1::SCommand{
                                                    .name    = "kbdinset",
                                                    .match   = IPC::Socket1::COMMAND_MATCH_EXACT,
                                                    .handler = [](const IPC::Socket1::SRequest&) -> IPC::Socket1::SResponse {
                                                        const auto W    = Desktop::focusState()->window();
                                                        const auto SURF = W ? W->resource() : nullptr;
                                                        for (const auto& i : g_insets) {
                                                            if (SURF && i.surface.lock() == SURF)
                                                                return "1 " + std::to_string(i.sent);
                                                        }
                                                        return "0";
                                                    },
                                                });
    return {"droidloom-insets", "Keyboard height for Android windows", "ander", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    g_listeners.clear();
    if (g_cmd)
        HyprlandAPI::unregisterHyprCtlCommand(g_handle, g_cmd);
    g_cmd.reset();
    // nothing of this library may stay behind in libwayland
    while (!g_insets.empty())
        wl_resource_destroy(g_insets.back().res);
    while (!g_others.empty())
        wl_resource_destroy(g_others.back());
    if (g_global)
        wl_global_destroy(g_global);
    g_global = nullptr;
}
