#include <fcitx/addonfactory.h>
#include <fcitx/addonmanager.h>
#include <fcitx/instance.h>
#include <fcitx/candidatelist.h>
#include <cstdio>
#include <fcitx/inputcontext.h>
#include <fcitx/inputpanel.h>
#include <fcitx/surroundingtext.h>
#include <fcitx/userinterface.h>
#include <fcitx-utils/event.h>
#include <glib.h>
#include <cstring>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

using namespace fcitx;

class EditKeys final : public AddonInstance {
    Instance *instance;
    std::unique_ptr<HandlerTableEntry<EventHandler>> shiftGuard, modeWatcher;
    std::string lastMode;
    int fd = -1;
    std::unique_ptr<EventSourceIO> watcher;
    std::string path = std::string(g_get_user_runtime_dir()) + "/fcitx-editkeys.sock";

    // While composing, never forward an unhandled edit into the document.
    static KeySym compositionKey(char action) {
        switch (action) {
        case 'a': case 's': return FcitxKey_Home;
        case 'e': case 't': return FcitxKey_End;
        case 'b': case 'r': return FcitxKey_Left;
        case 'l': case 'f': case 'v': return FcitxKey_Right;
        case 'p': return FcitxKey_Up;
        case 'j': case 'n': return FcitxKey_Down;
        case 'h': return FcitxKey_BackSpace;
        case 'd': return FcitxKey_Delete;
        default: return FcitxKey_None;
        }
    }

    bool edit(char code) {
        const char action = g_ascii_tolower(code);
        auto *ic = instance->lastFocusedInputContext();
        if (!ic || !ic->hasFocus()) return false;
        auto &panel = ic->inputPanel();
        if (!panel.preedit().empty() || !panel.clientPreedit().empty()) {
            auto sym = compositionKey(action);
            if (sym != FcitxKey_None) {
                KeyEvent press(ic, Key(sym));
                ic->keyEvent(press);
                KeyEvent release(ic, Key(sym), true);
                ic->keyEvent(release);
                return true;
            }
            ic->reset();
            panel.reset();
            ic->updatePreedit(true);
            ic->updateUserInterface(UserInterfaceComponent::InputPanel);
            return true;
        }
        // Uppercase requests come from terminals. Readline owns their buffer.
        if (action != code || !strchr("wukx", action) || ic->capabilityFlags().testAny(CapabilityFlag::PasswordOrSensitive)) return false;
        auto &text = ic->surroundingText();
        if (!text.isValid() || text.anchor() != text.cursor()) return false;
        const char *begin = text.text().c_str();
        const char *end = g_utf8_offset_to_pointer(begin, text.cursor());
        if (action != 'w') {
            const bool forward = action == 'k';
            const char *edge = end;
            if (forward) {
                while (*edge && *edge != '\n' && *edge != '\r') edge = g_utf8_next_char(edge);
            } else {
                while (edge > begin && edge[-1] != '\n' && edge[-1] != '\r') edge = g_utf8_prev_char(edge);
            }
            int count = forward ? g_utf8_strlen(end, edge-end) : g_utf8_strlen(edge, end-edge);
            if (count) ic->deleteSurroundingText(forward ? 0 : -count, count);
            return true;
        }
        const char *start = end;
        bool inWord = false;
        while (start > begin) {
            const char *prev = g_utf8_prev_char(start);
            const auto ch = g_utf8_get_char(prev);
            if (inWord && g_unichar_isspace(ch)) break;
            if (!g_unichar_isspace(ch)) inWord = true;
            start = prev;
        }
        int count = g_utf8_strlen(start, end-start);
        if (!count) return false;
        ic->deleteSurroundingText(-count, count);
        return true;
    }

    bool receive() {
        sockaddr_un client{};
        socklen_t size = sizeof(client);
        char action;
        if (recvfrom(fd, &action, 1, 0, reinterpret_cast<sockaddr*>(&client), &size) != 1) return true;
        if (!g_ascii_isalpha(action) || !strchr("aebfpndhjlstrvwukx", g_ascii_tolower(action))) return true;
        char result = edit(action) ? '1' : '0';
        sendto(fd, &result, 1, 0, reinterpret_cast<sockaddr*>(&client), size);
        return true;
    }

public:
    explicit EditKeys(Instance *i) : instance(i) {
        // A modifier-only switch is armed on press and fired on release.
        // Filter the press without accepting it, so the app still sees Shift.
        shiftGuard = i->watchEvent<EventType::InputContextKeyEvent>(
            EventWatcherPhase::PreInputMethod, [this](KeyEvent &event) {
                if (event.isRelease() || event.origKey().sym() != FcitxKey_Shift_L) return;
                auto *ic = event.inputContext();
                if (instance->inputMethod(ic) != "pinyin") return;
                auto &panel = ic->inputPanel();
                auto candidates = panel.candidateList();
                if (!panel.preedit().empty() || !panel.clientPreedit().empty() ||
                    (candidates && candidates->size() > 0)) event.filter();
            });
        modeWatcher = i->watchEvent<EventType::InputContextInputMethodActivated>(
            EventWatcherPhase::PostInputMethod, [this](InputMethodActivatedEvent &event) {
                const auto &mode = event.name();
                if (!lastMode.empty() && mode != lastMode)
                    std::fprintf(stderr, "ime-mode: %s -> %s\n", lastMode.c_str(), mode.c_str());
                lastMode = mode;
            });

        sockaddr_un addr{};
        addr.sun_family = AF_UNIX;
        if (path.size() >= sizeof(addr.sun_path)) return;
        path.copy(addr.sun_path, path.size());
        fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
        if (fd < 0) return;
        unlink(path.c_str());
        if (bind(fd, reinterpret_cast<sockaddr*>(&addr), sizeof(addr)) != 0) return;
        watcher = i->eventLoop().addIOEvent(fd, IOEventFlag::In,
            [this](EventSourceIO*, int, IOEventFlags) { return receive(); });
    }
    ~EditKeys() override {
        watcher.reset();
        if (fd >= 0) { close(fd); unlink(path.c_str()); }
    }
};

class Factory final : public AddonFactory {
    AddonInstance *create(AddonManager *manager) override {
        return new EditKeys(manager->instance());
    }
};
FCITX_ADDON_FACTORY_V2(editkeys, Factory)
