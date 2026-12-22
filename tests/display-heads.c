// Give only this fixture's headless Sway outputs synthetic EDIDs. Sway assigns
// HEADLESS-N again on discovery, after wlroots initializes the output name.
#define _GNU_SOURCE
#define WLR_USE_UNSTABLE
#include <dlfcn.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <wlr/types/wlr_output.h>

void wlr_output_set_name(struct wlr_output *out, const char *name) {
    void (*set_name)(struct wlr_output *, const char *) = dlsym(RTLD_NEXT, "wlr_output_set_name");
    unsetenv("LD_PRELOAD");  // Never propagate the fixture to compositor children.
    const char *heads = getenv("TEST_HEADS");
    unsigned n;
    if (!out->name || !heads || sscanf(name, "HEADLESS-%u", &n) != 1 || !n || n > strlen(heads)) {
        set_name(out, name);
        return;
    }
    char role = heads[n - 1];
    if (role == 'L') {
        set_name(out, "eDP-1");
        return;
    }

    // Keep fresh connector names on reconnect. Only the serial follows the LG.
    set_name(out, name);
    out->make = strdup("LG Electronics");
    out->model = strdup("LG FULL HD");
    out->serial = strdup(role == 'C' ? "TEST-C" : role == 'R' ? "TEST-R" : "OTHER");
}
