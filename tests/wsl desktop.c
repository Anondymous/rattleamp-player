/* A small desktop that treats windows as the one in WSL does, which is not how others do. The tests run on it, as a player
 * that works on a usual desktop can still fail there. Written after reading Microsoft's source, but with none of it:
 * https://github.com/microsoft/weston-mirror (xwayland/window-manager.c and rdprail-shell/shell.c).
 *
 *  - Each window sits in one of the desktop's own, with room for a shadow around it.
 *  - It says that every window has a frame, also one that wants none. SDL then moves a window up and left by the size
 *    of that frame whenever it moves or resizes it.
 *  - The X server is never told where a "utility" window is. The mouse can't reach what is in it, asking where the mouse
 *    is gives nonsense over it, and it can't be dragged. Here such a window is just off the screen.
 *  - When a window is dragged by its title bar, Windows moves it. Only when it is let go does Linux hear of it.
 *  - A window that belongs to another stays over it, and gets the keyboard whenever the other one is clicked.
 *  - It first tells a new window that it is in the top left corner, and only then where it is.
 *  - A program is not told that its window was minimized.
 *  - A window that would have neither end of its title bar on the screen, or only on the taskbar at the bottom, is not
 *    moved at all.
 *  - Everything stands still while a window closes, and it can still be seen. If it was on the screen, a line says so.
 */
#include <X11/Xatom.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/extensions/shape.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

enum { TASKBAR = 72, MARGIN = 32, FRAME = 6, TITLE = 27, MOST = 32, OFF = -20000 };

struct one { Window window, frame, over; int x, y, w, h, utility, shown, minimized; };

static struct one all[MOST];
static int count;
static Display *display;
static Window root;

static Atom atom(const char *name) { return XInternAtom(display, name, False); }

static struct one *find(Window window) {
    for (int i = 0; i < count; i++) {
        if (all[i].window == window || all[i].frame == window) return &all[i];
    }
    return NULL;
}

/* Tells the window where it is now. */
static void tell(const struct one *one) {
    XConfigureEvent event = {
        .type = ConfigureNotify, .event = one->window, .window = one->window,
        .x = one->utility ? MARGIN : one->x, .y = one->utility ? MARGIN : one->y, .width = one->w, .height = one->h,
    };
    XSendEvent(display, one->window, False, StructureNotifyMask, (XEvent *)&event);
}

static void place(const struct one *one) {
    XMoveResizeWindow(display, one->frame, one->utility ? OFF : one->x - MARGIN, one->utility ? OFF : one->y - MARGIN,
                      one->w + 2 * MARGIN, one->h + 2 * MARGIN);
    XMoveResizeWindow(display, one->window, MARGIN, MARGIN, one->w, one->h);
    /* The mouse goes through the shadow. */
    XRectangle inside = { MARGIN, MARGIN, one->w, one->h };
    XShapeCombineRectangles(display, one->frame, ShapeInput, 0, 0, &inside, 1, ShapeSet, 0);
    XShapeCombineRectangles(display, one->frame, ShapeBounding, 0, 0, &inside, 1, ShapeSet, 0);
}

static void raise_it(struct one *one) {
    struct one *over = one->over ? find(one->over) : NULL;
    if (over) XRaiseWindow(display, over->frame);
    XRaiseWindow(display, one->frame);
    for (int i = 0; i < count; i++) {
        if (all[i].over == one->window && all[i].shown) XRaiseWindow(display, all[i].frame);
    }
}

static void activate(struct one *one) {
    for (int i = count - 1; i >= 0; i--) {
        if (all[i].over == one->window && all[i].shown) { activate(&all[i]); return; }
    }
    raise_it(one);
    XSetInputFocus(display, one->window, RevertToParent, CurrentTime);
    XChangeProperty(display, root, atom("_NET_ACTIVE_WINDOW"), XA_WINDOW, 32, PropModeReplace, (unsigned char *)&one->window, 1);
}

static int is_utility(Window window) {
    Atom type;
    int format, utility = 0;
    unsigned long items, after;
    unsigned char *data = NULL;
    if (XGetWindowProperty(display, window, atom("_NET_WM_WINDOW_TYPE"), 0, 1, False, XA_ATOM, &type, &format, &items, &after, &data) == Success && data) {
        utility = items == 1 && *(Atom *)data == atom("_NET_WM_WINDOW_TYPE_UTILITY");
        XFree(data);
    }
    return utility;
}

static void set_state(Window window, long state) {
    long value[2] = { state, None };
    XChangeProperty(display, window, atom("WM_STATE"), atom("WM_STATE"), 32, PropModeReplace, (unsigned char *)value, 2);
}

static void show(Window window) {
    struct one *one = find(window);
    if (!one) {
        XWindowAttributes now;
        if (count == MOST || !XGetWindowAttributes(display, window, &now)) return;
        one = &all[count++];
        *one = (struct one){ .window = window, .x = now.x, .y = now.y, .w = now.width, .h = now.height };
        one->frame = XCreateSimpleWindow(display, root, OFF, OFF, now.width + 2 * MARGIN, now.height + 2 * MARGIN, 0, 0, 0);
        XSelectInput(display, one->frame, SubstructureRedirectMask | SubstructureNotifyMask);
        XSetWindowBackgroundPixmap(display, one->frame, None);
        XAddToSaveSet(display, window);
        XGrabButton(display, Button1, AnyModifier, window, True, ButtonPressMask, GrabModeSync, GrabModeSync, None, None);
        XReparentWindow(display, window, one->frame, MARGIN, MARGIN);
    }
    one->utility = is_utility(window);
    if (!XGetTransientForHint(display, window, &one->over)) one->over = None;
    one->shown = 1;
    place(one);
    /* All windows, whether they have a frame or not. */
    long frame[4] = { MARGIN + FRAME, MARGIN + FRAME, MARGIN + TITLE, MARGIN + FRAME };
    XChangeProperty(display, window, atom("_NET_FRAME_EXTENTS"), XA_CARDINAL, 32, PropModeReplace, (unsigned char *)frame, 4);
    set_state(window, NormalState);
    XMapWindow(display, window);
    XMapWindow(display, one->frame);
    struct one corner = *one;
    corner.x = corner.y = MARGIN;
    tell(&corner);
    tell(one);
    activate(one);
}

/* The real one waits for Windows, which may then fade the window out. */
static void linger(const struct one *one) {
    int screen = DefaultScreen(display);
    if (one->shown && !one->utility && one->x < DisplayWidth(display, screen) && one->x + one->w > 0 && one->y < DisplayHeight(display, screen)) {
        printf("A window closed in sight\n");
        fflush(stdout);
    }
    usleep(200000);
}

/* Whether it would be moved there. */
static int in_reach(const struct one *one, int x, int y) {
    int screen = DefaultScreen(display), w = DisplayWidth(display, screen), left = x + 30, right = x + one->w + 2 * MARGIN - 30;
    return y + 10 >= 0 && y + 10 < DisplayHeight(display, screen) - TASKBAR && ((left >= 0 && left < w) || (right >= 0 && right < w));
}

static void hide(struct one *one) {
    linger(one);
    one->shown = 0;
    set_state(one->window, WithdrawnState);
    XUnmapWindow(display, one->frame);
}

/* What belongs to it stays, as Windows is never told that it does. */
static void minimize(struct one *one) {
    one->minimized = 1;
    XMoveWindow(display, one->frame, OFF, OFF);
    XSetInputFocus(display, root, RevertToParent, CurrentTime);
}

static void bring_back(struct one *one) {
    one->minimized = 0;
    place(one);
    activate(one);
}

/* Windows shows the window under the mouse all the time. Linux hears of one move, at the end. */
static void drag(struct one *one) {
    int from_x, from_y, x, y, inside_x, inside_y, now_x = one->x, now_y = one->y;
    unsigned buttons;
    Window r, child;
    XQueryPointer(display, root, &r, &child, &from_x, &from_y, &inside_x, &inside_y, &buttons);
    if (one->utility || !(buttons & Button1Mask)) return;
    do {
        usleep(4000);
        XQueryPointer(display, root, &r, &child, &x, &y, &inside_x, &inside_y, &buttons);
        now_x = one->x + x - from_x, now_y = one->y + y - from_y;
    } while (buttons & Button1Mask);
    one->x = now_x, one->y = now_y;
    place(one);
    tell(one);
}

static int ignore(Display *of, XErrorEvent *error) { return (void)of, (void)error, 0; }

int main(void) {
    display = XOpenDisplay(NULL);
    if (!display) return 1;
    root = DefaultRootWindow(display);
    XSetErrorHandler(ignore);
    XSelectInput(display, root, SubstructureRedirectMask | SubstructureNotifyMask);
    Atom supported[] = { atom("_NET_ACTIVE_WINDOW"), atom("_NET_WM_MOVERESIZE"), atom("_NET_FRAME_EXTENTS"), atom("_NET_WM_STATE") };
    XChangeProperty(display, root, atom("_NET_SUPPORTED"), XA_ATOM, 32, PropModeReplace, (unsigned char *)supported, 4);
    Window check = XCreateSimpleWindow(display, root, -10, -10, 1, 1, 0, 0, 0);
    XChangeProperty(display, check, atom("_NET_SUPPORTING_WM_CHECK"), XA_WINDOW, 32, PropModeReplace, (unsigned char *)&check, 1);
    XChangeProperty(display, root, atom("_NET_SUPPORTING_WM_CHECK"), XA_WINDOW, 32, PropModeReplace, (unsigned char *)&check, 1);
    for (;;) {
        XEvent event;
        XNextEvent(display, &event);
        struct one *one;
        switch (event.type) {
        case MapRequest: show(event.xmaprequest.window); break;
        case ConfigureRequest: {
            XConfigureRequestEvent *asked = &event.xconfigurerequest;
            one = find(asked->window);
            if (!one) {
                XWindowChanges to = { asked->x, asked->y, asked->width, asked->height, 0, None, Above };
                XConfigureWindow(display, asked->window, asked->value_mask & (CWX | CWY | CWWidth | CWHeight), &to);
                break;
            }
            if (asked->value_mask & CWWidth) one->w = asked->width;
            if (asked->value_mask & CWHeight) one->h = asked->height;
            int x = asked->value_mask & CWX ? asked->x : one->x, y = asked->value_mask & CWY ? asked->y : one->y;
            if (in_reach(one, x, y)) one->x = x, one->y = y;
            place(one);
            tell(one);
            break;
        }
        case ButtonPress:
            if ((one = find(event.xbutton.window))) activate(one);
            /* Keys that were pressed after it come after it. */
            XAllowEvents(display, ReplayPointer, event.xbutton.time);
            XAllowEvents(display, AsyncKeyboard, event.xbutton.time);
            break;
        case ClientMessage:
            if (!(one = find(event.xclient.window))) break;
            if (event.xclient.message_type == atom("_NET_WM_MOVERESIZE")) drag(one);
            else if (event.xclient.message_type == atom("WM_CHANGE_STATE")) minimize(one);
            else if (event.xclient.message_type == atom("_NET_ACTIVE_WINDOW")) one->minimized ? bring_back(one) : one->shown ? activate(one) : show(one->window);
            break;
        case UnmapNotify:
            one = find(event.xunmap.window);
            if (one && event.xunmap.window == one->window && event.xunmap.event == one->frame && one->shown) hide(one);
            break;
        case DestroyNotify:
            one = find(event.xdestroywindow.window);
            if (one && event.xdestroywindow.window == one->window) {
                linger(one);
                Window over = one->over;
                XDestroyWindow(display, one->frame);
                *one = all[--count];
                if ((one = find(over)) && !one->minimized) activate(one);
            }
            break;
        }
    }
}
