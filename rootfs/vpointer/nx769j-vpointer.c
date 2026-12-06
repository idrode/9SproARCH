// nx769j-vpointer: keeps a virtual pointer (mouse) device in Hyprland that
// never moves. The phone has no mouse, and without any pointer device
// Hyprland gives no app a wl_pointer and refuses pointer focus; the Hyprland
// plugin (PhoneTouch.cpp) needs both to send kitty the clicks of the Termux
// style touch selection. Started from nx769j.lua; restarts itself if the
// compositor goes away (exits, Hyprland's exec restarts it with the session).
#include <stdio.h>
#include <string.h>
#include <wayland-client.h>
#include "wlr-virtual-pointer-unstable-v1-client-protocol.h"

static struct zwlr_virtual_pointer_manager_v1 *mgr;
static struct wl_seat *seat;

static void global(void *data, struct wl_registry *reg, uint32_t name, const char *iface, uint32_t ver) {
    if (!strcmp(iface, zwlr_virtual_pointer_manager_v1_interface.name))
        mgr = wl_registry_bind(reg, name, &zwlr_virtual_pointer_manager_v1_interface, 1);
    else if (!strcmp(iface, wl_seat_interface.name) && !seat)
        seat = wl_registry_bind(reg, name, &wl_seat_interface, 1);
}
static void global_remove(void *data, struct wl_registry *reg, uint32_t name) {}
static const struct wl_registry_listener reg_listener = {global, global_remove};

int main(void) {
    struct wl_display *dpy = wl_display_connect(NULL);
    if (!dpy) {
        fprintf(stderr, "nx769j-vpointer: no Wayland display\n");
        return 1;
    }
    struct wl_registry *reg = wl_display_get_registry(dpy);
    wl_registry_add_listener(reg, &reg_listener, NULL);
    wl_display_roundtrip(dpy);
    if (!mgr) {
        fprintf(stderr, "nx769j-vpointer: no zwlr_virtual_pointer_manager_v1\n");
        return 1;
    }
    zwlr_virtual_pointer_manager_v1_create_virtual_pointer(mgr, seat);
    wl_display_flush(dpy);
    while (wl_display_dispatch(dpy) != -1) {}
    return 0;
}
