# Hyprland candidate actions on Omarchy

The Wayland panel paints candidate actions on its own surface and routes hover and activation to Fcitx's CandidateMenu. X11 is unchanged. The patch is LGPL-2.1-or-later, like the upstream files. No input data or binaries are bundled.

Use a clean checkout of https://github.com/fcitx/fcitx5 at 71b4a4cff8d4fef9928583173c70957c8204c96d (5.1.24). Run with the Arch fcitx5 build dependencies and Ninja in a managed build directory. The service drop-in is specific to the existing Omarchy editkeys addon path and fcitx5 5.1.24-1.

```bash
# SETUP is the path to this setup repository. Start in the Fcitx source checkout.
git apply "$SETUP/fcitx/wayland-menu.patch"
cmake -S . -B build -G Ninja -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=Release -DUSE_SYSTEM_YOGA=ON -DENABLE_TEST=OFF -DENABLE_TESTING_ADDONS=OFF -DENABLE_ENCHANT=OFF -DENABLE_EMOJI=OFF -DBUILD_SPELL_DICT=OFF
ninja -C build -j4 classicui src/ui/classic/classicui.conf src/ui/classic/themes/{default,default-dark}/theme.conf
DESTDIR="$PWD/stage" cmake --install build/src/ui/classic
install -Dm755 stage/usr/lib/fcitx5/libclassicui.so ~/.local/lib/omarchy-ime-menu/5.1.24/libclassicui.so
install -Dm644 "$SETUP/fcitx/wayland-menu.conf" ~/.config/systemd/user/omarchy-fcitx5.service.d/wayland-menu.conf
systemctl --user daemon-reload
systemctl --user restart omarchy-fcitx5
```

Check both hover states with a Pinyin candidate and right-click again to dismiss. On package version mismatch the next start uses the stock plugin. For rollback remove only the wayland-menu.conf drop-in and repeat the last two commands.
