// A stable US keyboard and pointer for the disposable compositor. Hotplugging
// virtual devices while Slurp owns a selection can interrupt the grab.
#include <stdio.h>
#include <string.h>
#include <xkbcommon/xkbcommon.h>
#include "keyboard.h"
#include "pointer.h"

static struct wl_seat *seat;
static struct zwp_virtual_keyboard_manager_v1 *keyboards;
static struct zwlr_virtual_pointer_manager_v1 *pointers;

static void add(void *data, struct wl_registry *registry, uint32_t id,
                const char *interface, uint32_t version) {
    if (!strcmp(interface, wl_seat_interface.name))
        seat = wl_registry_bind(registry, id, &wl_seat_interface, 1);
    if (!strcmp(interface, zwp_virtual_keyboard_manager_v1_interface.name))
        keyboards = wl_registry_bind(registry, id, &zwp_virtual_keyboard_manager_v1_interface, 1);
    if (!strcmp(interface, zwlr_virtual_pointer_manager_v1_interface.name))
        pointers = wl_registry_bind(registry, id, &zwlr_virtual_pointer_manager_v1_interface, 1);
}

static void remove_global(void *data, struct wl_registry *registry, uint32_t id) {}

int main(void) {
    struct wl_display *display = wl_display_connect(NULL);
    if (!display) return 1;
    const struct wl_registry_listener listener = {add, remove_global};
    wl_registry_add_listener(wl_display_get_registry(display), &listener, NULL);
    wl_display_roundtrip(display);
    if (!seat || !keyboards || !pointers) return 1;

    struct zwp_virtual_keyboard_v1 *keyboard =
        zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(keyboards, seat);
    struct zwlr_virtual_pointer_v1 *pointer =
        zwlr_virtual_pointer_manager_v1_create_virtual_pointer(pointers, seat);
    struct xkb_context *context = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    struct xkb_rule_names names = {.layout = "us"};
    struct xkb_keymap *map = xkb_keymap_new_from_names(context, &names, 0);
    char *text = xkb_keymap_get_as_string(map, XKB_KEYMAP_FORMAT_TEXT_V1);
    FILE *file = tmpfile();
    fwrite(text, 1, strlen(text) + 1, file);
    fflush(file);
    zwp_virtual_keyboard_v1_keymap(keyboard, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1,
                                   fileno(file), strlen(text) + 1);

    char command;
    unsigned a, b;
    while (wl_display_roundtrip(display) >= 0) {
        puts("ready");
        fflush(stdout);
        if (scanf(" %c %u %u", &command, &a, &b) != 3) break;
        if (command == 'k' || command == 'd') {
            zwp_virtual_keyboard_v1_modifiers(keyboard, b, 0, 0, 0);
            zwp_virtual_keyboard_v1_key(keyboard, 0, a, WL_KEYBOARD_KEY_STATE_PRESSED);
        }
        if (command == 'k' || command == 'u') {
            zwp_virtual_keyboard_v1_key(keyboard, 0, a, WL_KEYBOARD_KEY_STATE_RELEASED);
            zwp_virtual_keyboard_v1_modifiers(keyboard, command == 'u' ? b : 0, 0, 0, 0);
        } else if (command == 'm') {
            zwlr_virtual_pointer_v1_motion(pointer, 0, wl_fixed_from_int(a), wl_fixed_from_int(b));
            zwlr_virtual_pointer_v1_frame(pointer);
        }
    }
    return 0;
}
