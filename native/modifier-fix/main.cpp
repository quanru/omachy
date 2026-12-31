// Hyprland 0.57.2 compatibility fix. Remove only modifiers contributed by
// a departing keyboard, preserving modifiers held on other shared devices.
#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#include <hyprland/src/protocols/VirtualKeyboard.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <map>

static CHyprSignalListener created, layout;
static std::map<IKeyboard*, CHyprSignalListener> watches;

static void watch(const SP<IKeyboard>& kb) {
    if (!kb || watches.contains(kb.get()))
        return;
    watches.emplace(kb.get(), kb->m_events.destroy.listen([keyboard = kb] {
        const auto key = keyboard.get();
        auto& mgr = g_pInputManager;
        if (mgr && key->m_xkbKeymap && key->m_enabled) {
            auto clear = key->getModifiers();
            for (const auto& other : mgr->m_keyboards) {
                if (!clear || !other || other.get() == key || !other->m_enabled || !other->m_xkbKeymap || !other->shareStates())
                    continue;
                if (other->isVirtual() && mgr->shouldIgnoreVirtualKeyboard(other))
                    continue;
                clear &= ~other->getModifiers();
            }
            mgr->m_lastMods &= ~clear;
        }
        watches.erase(key);
    }));
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE) {
    if (std::string_view(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash())
        throw std::runtime_error("Modifier fix: Hyprland ABI mismatch");
    for (const auto& kb : g_pInputManager->m_keyboards)
        watch(kb);
    created = PROTO::virtualKeyboard->m_events.newKeyboard.listen([](const auto&) {
        for (const auto& kb : g_pInputManager->m_keyboards)
            watch(kb);
    });
    layout = Event::bus()->m_events.input.keyboard.layout.listen([](const auto& kb, const auto&) { watch(kb); });
    return {"modifier-reconcile", "Clear stale shortcut modifiers on keyboard removal", "local", "1.0"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    created.reset();
    layout.reset();
    watches.clear();
}
