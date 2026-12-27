#!/usr/bin/env bash
cd ~
sudo pacman -Rns --noconfirm niri quickshell
find ~/.config -maxdepth 1 -lname '*dotfiles-zerda*' -delete
rm -rf ~/.config/{niri,quickshell,noctalia,ghostty,wallust} ~/.cache/{quickshell,noctalia,wallust} ~/.local/state/quickshell ~/.dotfiles-zerda
git clone https://github.com/kyoubitt/dotfiles.git ~/.dotfiles-zerda
cd ~/.dotfiles-zerda
sed -i 's/awww-git/awww/' install.sh
git -c user.name=local -c user.email=local@local commit -qam "use awww" || true
bash install.sh
sudo pacman -S --needed --noconfirm kirigami
yay -S --needed --noconfirm ttf-material-symbols-variable-git
echo "All done. Type: reboot"
