// What can't be done from Rattle, or can't be promised from there.
//
// Rattle's proof check takes each of these functions at its word: that it is safe whatever it is given, as long
// as each text ends with a zero byte and isn't very long (which the check proves of every call) and each pointer is one
// that SDL gave out and hasn't taken back (which src/sdl.rt sees to). Whatever else could do harm, they check.

#include <SDL.h>
#include <SDL_syswm.h>
#include <SDL_ttf.h>
#include <X11/Xatom.h>
#include <X11/Xproto.h>
#include <X11/Xutil.h>
#include <X11/extensions/shape.h>
#include <limits.h>
#include <stddef.h>
#include <string.h>

static XErrorHandler usual_handler;

// Without this, the player quits if something is sent to a window that is just gone. SDL does that by itself: it wakes
// itself up with a message to one of our windows, which can arrive after that window has ended.
static int forgive(Display *display, XErrorEvent *error) {
    int gone = error->error_code == BadWindow || error->error_code == BadDrawable;
    // A window that can't be seen can't get the keyboard.
    int hidden = error->error_code == BadMatch && error->request_code == X_SetInputFocus;
    return gone || hidden || !usual_handler ? 0 : usual_handler(display, error);
}

// How SDL is to treat the mouse, the screen and errors. Call this before it starts.
void rattleamp_hints(void) {
    // SDL passes every error on to the handler that it finds when it starts.
    XErrorHandler before = XSetErrorHandler(forgive);
    if (before != forgive) usual_handler = before;
    // Without this, SDL drops a click that also gives the window focus.
    SDL_SetHint(SDL_HINT_MOUSE_FOCUS_CLICKTHROUGH, "1");
    // With it, SDL can miss that a button is let go if a window changes its size meanwhile. It then also misses
    // the next click. The desktop does the same without SDL's help.
    SDL_SetHint(SDL_HINT_MOUSE_AUTO_CAPTURE, "0");
    // Pictures go straight to the X server. SDL's other way is through OpenGL, which takes several times as long. SDL
    // avoids that under WSL by itself, but may not see that it is there if WSL can't start Windows programs.
    SDL_SetHint(SDL_HINT_FRAMEBUFFER_ACCELERATION, "0");
}

static int is_wsl(Display *display) {
    static int answer = -1;
    if (answer >= 0) return answer;
    Window root = DefaultRootWindow(display);
    Atom type;
    int format;
    unsigned long items, after;
    unsigned char *check = NULL, *name = NULL;
    // The desktop has a window of its own that says who it is.
    if (XGetWindowProperty(display, root, XInternAtom(display, "_NET_SUPPORTING_WM_CHECK", False), 0, 1, False, XA_WINDOW,
                           &type, &format, &items, &after, &check) == Success && check && format == 32 && items == 1
        && XGetWindowProperty(display, *(Window *)check, XInternAtom(display, "_NET_WM_NAME", False), 0, 16, False, AnyPropertyType,
                              &type, &format, &items, &after, &name) == Success && name && format == 8) {
        // Xlib ends it with a zero byte. Before a desktop has said its name, this has no answer yet, and asks again.
        answer = !strcmp((const char *)name, "Weston WM");
    }
    if (check) XFree(check);
    if (name) XFree(name);
    return answer > 0;
}

// WSL's desktop puts each window into one of its own, with room for a shadow around it, also if it has none. It lets the
// mouse through there, but doesn't tell the X server so. With two windows side by side, the shadow of the upper one then
// takes the clicks on the edge of the other, such as on the player's X. This tells the X server. Other desktops can have a
// title bar there, which has to work.
static void let_mouse_through_shadow(Display *display, Window window) {
    Window root, parent, *children = NULL;
    unsigned count, w, h, border, depth;
    int x, y;
    if (!is_wsl(display) || !XQueryTree(display, window, &root, &parent, &children, &count)) return;
    if (children) XFree(children);
    if (parent == root || !XGetGeometry(display, window, &root, &x, &y, &w, &h, &border, &depth)) return;
    XRectangle inside = { (short)x, (short)y, (unsigned short)w, (unsigned short)h };
    XShapeCombineRectangles(display, parent, ShapeInput, 0, 0, &inside, 1, ShapeSet, Unsorted);
}

// The mouse while it drags one of our windows along. The X server gets its place wrong under WSL then: the desktop counts
// from where it has just put the window, but tells the X server of that place only with its next picture. Until then the
// mouse seems to be off by as far as the window went, and a window that follows it jumps back and forth. The window itself
// hears of its new place at once. So this adds up that place and where in the window the mouse is.
static struct {
    // The window that was pressed last, unless the desktop took that press. The X server never uses 0.
    Window window;
    int corner_x, corner_y, x, y;
    // Whether that button is still down, and whether the window has moved since then.
    int held, moved;
    // Whether we have asked for all news of the mouse.
    int grabbed;
} dragged;

static void end_grab(Display *display) {
    if (!dragged.grabbed) return;
    XUngrabPointer(display, CurrentTime);
    XFlush(display);
    dragged.grabbed = 0;
}

// SDL shows this every event of the X server before it deals with it.
static int listen(void *data, SDL_Event *event) {
    (void)data;
    if (event->type != SDL_SYSWMEVENT) return 1;
    const SDL_SysWMmsg *message = event->syswm.msg;
    if (message->subsystem != SDL_SYSWM_X11) return 0;
    const XEvent *news = &message->msg.x11.event;
    if (news->type == ButtonPress && news->xbutton.button == Button1) {
        const XButtonEvent *press = &news->xbutton;
        dragged.window = press->window;
        dragged.corner_x = press->x_root - press->x;
        dragged.corner_y = press->y_root - press->y;
        dragged.x = press->x_root;
        dragged.y = press->y_root;
        dragged.held = 1;
        dragged.moved = 0;
    } else if (news->type == ConfigureNotify && news->xconfigure.send_event && news->xconfigure.window == dragged.window) {
        // Only those that the desktop sends say where on the screen it is.
        const XConfigureEvent *now = &news->xconfigure;
        if (now->x != dragged.corner_x || now->y != dragged.corner_y) dragged.moved = 1;
        dragged.corner_x = now->x;
        dragged.corner_y = now->y;
    } else if (news->type == ReparentNotify || (news->type == ConfigureNotify && !news->xconfigure.send_event)) {
        // The desktop put it into its own window, or gave it another size there.
        let_mouse_through_shadow(news->xany.display, news->xany.window);
    } else if (news->type == MotionNotify && news->xmotion.window == dragged.window) {
        dragged.x = dragged.corner_x + news->xmotion.x;
        dragged.y = dragged.corner_y + news->xmotion.y;
    } else if (news->type == ButtonRelease && news->xbutton.button == Button1) {
        // Its place is only the last one again, but wrongly counted from where the window is now.
        dragged.held = 0;
        end_grab(news->xbutton.display);
    }
    // Nobody else needs these.
    return 0;
}

// SDL forgets this whenever it starts, so it can't be in rattleamp_hints.
static void start_listening(void) {
    SDL_SetEventFilter(listen, NULL);
    SDL_EventState(SDL_SYSWMEVENT, SDL_ENABLE);
}

// SDL takes text without its length. These get that too, as it comes with any text from Rattle, and leave it out.
SDL_Window *rattleamp_window(const char *title, size_t length, int x, int y, int w, int h, Uint32 flags) {
    (void)length;
    start_listening();
    return SDL_CreateWindow(title, x, y, w, h, flags);
}

// A window that belongs to another: it stays over that one, and has no place of its own in the taskbar.
// SDL also has "utility" windows for this, but WSL shows those without ever telling Linux where they are. The mouse then
// can't click in them or drag them, and asking where it is gives nonsense while it is over one.
SDL_Window *rattleamp_window_of(SDL_Window *owner, const char *title, size_t length, int x, int y, int w, int h, Uint32 flags) {
    (void)length;
    SDL_Window *window = SDL_CreateWindow(title, x, y, w, h, flags | SDL_WINDOW_HIDDEN);
    if (!window) return NULL;
    // The desktop only looks at this when the window first shows.
    SDL_SetWindowModalFor(window, owner);
    SDL_ShowWindow(window);
    return window;
}

// Drawing for a window. It is always SDL's own, without the graphics card, which under WSL takes about four times as
// much processor time. The promises in src/sdl.rt about drawing are only checked for this one.
SDL_Renderer *rattleamp_renderer(SDL_Window *window) {
    return SDL_CreateRenderer(window, -1, SDL_RENDERER_SOFTWARE);
}

TTF_Font *rattleamp_font(const char *file, size_t length, int size) {
    (void)length;
    return TTF_OpenFont(file, size);
}

SDL_Surface *rattleamp_write(TTF_Font *font, const char *text, size_t length, SDL_Color color) {
    (void)length;
    return TTF_RenderUTF8_Blended(font, text, color);
}

int rattleamp_measure(TTF_Font *font, const char *text, size_t length, int width, int *count) {
    (void)length;
    return TTF_MeasureUTF8(font, text, width, NULL, count);
}

// A picture from 4 bytes a pixel: red, green, blue, alpha. SDL reads w * h * 4 bytes, so there have to be that many.
SDL_Texture *rattleamp_picture(SDL_Renderer *renderer, int w, int h, const Uint8 *pixels, size_t length) {
    if (w <= 0 || h <= 0 || w > INT_MAX / 4 || length != (size_t)w * (size_t)h * 4) {
        SDL_SetError("A picture has the wrong size");
        return NULL;
    }
    SDL_Texture *texture = SDL_CreateTexture(renderer, SDL_PIXELFORMAT_RGBA32, SDL_TEXTUREACCESS_STATIC, w, h);
    if (!texture) return NULL;
    SDL_UpdateTexture(texture, NULL, pixels, w * 4);
    SDL_SetTextureBlendMode(texture, SDL_BLENDMODE_BLEND);
    return texture;
}

// The speakers, for stereo sound that SDL is handed and never asks for. 0 if they can't be used.
SDL_AudioDeviceID rattleamp_speakers(int rate, Uint16 samples) {
    // SDL checks neither of these. With odd ones it can wait for ever.
    if (rate < 8000 || rate > 192000 || samples < 128 || samples > 8192 || (samples & (samples - 1))) {
        SDL_SetError("The speakers can't play at this rate");
        return 0;
    }
    SDL_AudioSpec wanted = { .freq = rate, .format = AUDIO_S16LSB, .channels = 2, .samples = samples };
    // With no changes allowed, SDL converts from this format to the speakers' own.
    return SDL_OpenAudioDevice(NULL, 0, &wanted, NULL, 0);
}

// Lets the desktop move a window when its title bar is dragged, the same way as for any other
// window. The program then hears nothing until it is let go, so this is not for the list, which docks while it is
// dragged, nor for the player while the list is docked at its side and has to go along: the player moves those itself.
//
// SDL only offers this through a function that it calls on each click. It has to be in C, because C
// must never call into Rattle.

enum { WINDOWS = 3, AREAS = 4 };

static struct areas { int count; SDL_Rect area[AREAS]; } windows[WINDOWS];

// Rattle's proof check takes it as given that these are the same on both sides.
_Static_assert(sizeof(SDL_Event) == 56 && _Alignof(SDL_Event) == 8, "RawEvent in src/sdl.rt");
_Static_assert(sizeof(SDL_Rect) == 16 && offsetof(SDL_Rect, w) == 8 && offsetof(SDL_Rect, h) == 12, "Rect");
_Static_assert(sizeof(SDL_Color) == 4 && offsetof(SDL_Color, b) == 2 && offsetof(SDL_Color, a) == 3, "Color");
_Static_assert(sizeof(int) == 4 && sizeof(size_t) == 8, "c_int and lengths");

static SDL_HitTestResult hit(SDL_Window *window, const SDL_Point *place, void *data) {
    (void)window;
    const struct areas *areas = data;
    for (int i = 0; i < areas->count; i++) {
        if (!SDL_PointInRect(place, &areas->area[i])) continue;
        // The desktop drags this one, and not we.
        dragged.window = 0;
        dragged.held = dragged.moved = 0;
        return SDL_HITTEST_DRAGGABLE;
    }
    return SDL_HITTEST_NORMAL;
}

// Each window has its own `which`, from 0 up to, but not including, WINDOWS.
void rattleamp_drag_by(SDL_Window *window, int which, const SDL_Rect *areas, size_t count) {
    if (which < 0 || which >= WINDOWS || count > AREAS) return;
    for (size_t i = 0; i < count; i++) windows[which].area[i] = areas[i];
    windows[which].count = (int)count;
    SDL_SetWindowHitTest(window, hit, &windows[which]);
}

// While a window changes its size under a held button, the X server can stop telling it about the mouse. Then
// SDL never hears that the button was let go, and takes the next click for the same one, so it would do
// nothing. This tells SDL. If the real news still comes, SDL ignores the second one.
static void let_go(Display *display, Window window) {
    XEvent event = { .xbutton = { .type = ButtonRelease, .window = window, .button = Button1, .state = Button1Mask } };
    XSendEvent(display, window, False, ButtonReleaseMask, &event);
    XFlush(display);
}

// Where the mouse is on the screen now, and whether its left button is down. After it has dragged one of our windows along,
// this is where it let go, until the next press. While a button is held, SDL's own answer can be old, and its events stop at the
// window's edge. So this asks the X server, and only SDL if there is none.
int rattleamp_mouse(SDL_Window *window, int *x, int *y) {
    SDL_SysWMinfo info;
    SDL_VERSION(&info.version);
    if (SDL_GetWindowWMInfo(window, &info) && info.subsystem == SDL_SYSWM_X11) {
        Display *display = info.info.x11.display;
        Window root, child;
        int inside_x, inside_y;
        unsigned buttons;
        if (XQueryPointer(display, info.info.x11.window, &root, &child, x, y, &inside_x, &inside_y, &buttons)) {
            int down = (buttons & Button1Mask) != 0;
            // `dragged` has to be as new as that.
            SDL_PumpEvents();
            if (down && dragged.held && dragged.moved) {
                // SDL ends the X server's own grab when it likes, and then nothing is heard of the mouse outside the window. So
                // this asks again each time.
                dragged.grabbed |= XGrabPointer(display, dragged.window, False, PointerMotionMask | ButtonReleaseMask,
                                                GrabModeAsync, GrabModeAsync, None, None, CurrentTime) == GrabSuccess;
            } else {
                end_grab(display);
            }
            if (dragged.moved) *x = dragged.x, *y = dragged.y;
            if (!down && (SDL_GetMouseState(NULL, NULL) & SDL_BUTTON_LMASK)) let_go(display, info.info.x11.window);
            return down;
        }
    }
    return (SDL_GetGlobalMouseState(x, y) & SDL_BUTTON_LMASK) != 0;
}

// Gives a window another size, and leaves its corner where it is. SDL's own way also moves the window, to where it was less
// the size of its frame. WSL says that every window has one, also those without, so with SDL's way a window goes up and
// left each time.
void rattleamp_resize(SDL_Window *window, int w, int h) {
    SDL_SysWMinfo info;
    SDL_VERSION(&info.version);
    if (!SDL_GetWindowWMInfo(window, &info) || info.subsystem != SDL_SYSWM_X11) {
        SDL_SetWindowSize(window, w, h);
        return;
    }
    Display *display = info.info.x11.display;
    Window id = info.info.x11.window;
    XSizeHints *hints = XAllocSizeHints();
    if (!hints) return;
    long given;
    XGetWMNormalHints(display, id, hints, &given);
    // These say that the user can't resize it.
    hints->min_width = hints->max_width = w;
    hints->min_height = hints->max_height = h;
    hints->flags |= PMinSize | PMaxSize;
    XSetWMNormalHints(display, id, hints);
    XFree(hints);
    XResizeWindow(display, id, w, h);
    // The desktop does it, mostly within a millisecond or two. Drawing before that would be for the old size.
    for (int waited = 0; waited < 100; waited++) {
        XWindowAttributes now;
        XSync(display, False);
        if (!XGetWindowAttributes(display, id, &now) || (now.width == w && now.height == h)) break;
        SDL_Delay(1);
    }
    // Now SDL hears of it.
    SDL_PumpEvents();
}

// Puts what was drawn in these parts of the window on the screen, and only that. SDL's own way sends the whole window each
// time, all the way to Windows.
void rattleamp_show(SDL_Window *window, SDL_Renderer *renderer, const SDL_Rect *areas, size_t count) {
    enum { MOST = 16 };
    SDL_Rect parts[MOST], whole = { 0, 0, 0, 0 };
    int shown = 0;
    SDL_GetWindowSize(window, &whole.w, &whole.h);
    SDL_RenderFlush(renderer);
    if (count > MOST) areas = &whole, count = 1;
    for (size_t i = 0; i < count; i++) {
        // SDL adds these up without checking.
        long long left = SDL_max(areas[i].x, 0), right = SDL_min((long long)areas[i].x + areas[i].w, whole.w);
        long long top = SDL_max(areas[i].y, 0), bottom = SDL_min((long long)areas[i].y + areas[i].h, whole.h);
        if (left < right && top < bottom) parts[shown++] = (SDL_Rect){ (int)left, (int)top, (int)(right - left), (int)(bottom - top) };
    }
    if (shown > 0) SDL_UpdateWindowSurfaceRects(window, parts, shown);
}

// Moves a window without waiting for the desktop to do it. SDL's own way waits until it has, which can take a
// tenth of a second under WSL, so a window that has to follow the mouse would jump.
void rattleamp_move(SDL_Window *window, int x, int y) {
    SDL_SysWMinfo info;
    SDL_VERSION(&info.version);
    if (SDL_GetWindowWMInfo(window, &info) && info.subsystem == SDL_SYSWM_X11) {
        XMoveWindow(info.info.x11.display, info.info.x11.window, x, y);
        XFlush(info.info.x11.display);
    } else {
        SDL_SetWindowPosition(window, x, y);
    }
}
