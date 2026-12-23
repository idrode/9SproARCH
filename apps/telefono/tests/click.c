// click X Y [ms]: a press of the virtual pointer, in logical pixels of a
// 558 x 1240 screen (or W H from the environment). For screens.sh.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <wayland-client.h>
#include "wlr-virtual-pointer-unstable-v1-client-protocol.h"
static struct zwlr_virtual_pointer_manager_v1 *mgr;
static void global(void *d, struct wl_registry *r, uint32_t n, const char *i, uint32_t v) {
    if (!strcmp(i, zwlr_virtual_pointer_manager_v1_interface.name)) mgr = wl_registry_bind(r, n, &zwlr_virtual_pointer_manager_v1_interface, 1);
}
static void gone(void *d, struct wl_registry *r, uint32_t n) {}
static const struct wl_registry_listener l = {global, gone};
static uint32_t now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1000 + t.tv_nsec / 1000000; }
int main(int c, char **v) {
    struct wl_display *d = wl_display_connect(NULL);
    if (!d || c < 3) return 1;
    struct wl_registry *r = wl_display_get_registry(d);
    wl_registry_add_listener(r, &l, NULL);
    wl_display_roundtrip(d);
    if (!mgr) { fprintf(stderr, "sin puntero virtual\n"); return 1; }
    int w = getenv("W") ? atoi(getenv("W")) : 558, h = getenv("H") ? atoi(getenv("H")) : 1240;
    struct zwlr_virtual_pointer_v1 *p = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(mgr, NULL);
    zwlr_virtual_pointer_v1_motion_absolute(p, now(), atoi(v[1]), atoi(v[2]), w, h);
    zwlr_virtual_pointer_v1_frame(p); wl_display_roundtrip(d); usleep(60000);
    zwlr_virtual_pointer_v1_button(p, now(), 0x110, 1);
    zwlr_virtual_pointer_v1_frame(p); wl_display_roundtrip(d); usleep((c > 3 ? atoi(v[3]) : 70) * 1000);
    zwlr_virtual_pointer_v1_button(p, now(), 0x110, 0);
    zwlr_virtual_pointer_v1_frame(p); wl_display_roundtrip(d); usleep(60000);
    return 0;
}
