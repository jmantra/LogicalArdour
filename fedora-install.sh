#!/bin/bash

# Function to check if folder exists, make a backup if exists, create if not
backup_or_create_folder() {
    local folder="$1"

    if [ -d "$folder" ]; then
        echo "Folder '$folder' already exists. Making a backup..."
        cp -r "$folder" "${folder}_backup"
    else
        echo "Folder '$folder' does not exist. Creating folder..."
        mkdir -p "$folder"
    fi
}

chmod_opt_binaries() {
    sudo bash -c 'while IFS= read -r -d "" path; do
        sig=$(od -An -t x1 -N 4 "$path" 2>/dev/null | tr -d " \n" || true)
        if [ "$sig" = "7f454c46" ]; then
            chmod 755 "$path"
        fi
    done < <(find /opt/LogicalArdour -type f -print0)
    exit 0'
}



while true; do
  read -p "Do you already have Ardour installed? If you say no Ardour will be installed for you (y/n): " choice
  case "$choice" in
    y|Y )
      # Replace the URL with the actual link to the file you want to download
   echo "Skipping Ardour install"

      break
      ;;
    n|N )
      echo "Installing Ardour from repos"
    sudo dnf install ardour8 -y
      break
      ;;
    * )
      echo "Invalid input. Please enter y or n."
      ;;
  esac
done

# Continue with the rest of your script here
echo "Continuing with the rest of the script..."


sudo dnf install https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm -y

 sudo dnf install gstreamer1-plugins-{bad-\*,good-\*,base} gstreamer1-plugin-openh264 gstreamer1-libav --exclude=gstreamer1-plugins-bad-free-devel -y

sudo dnf install lame* --exclude=lame-devel -y


cd "$HOME/Downloads"


while true; do
  read -p "Do you want to download some loops? (3.5 GB)(Please Note: Loops can be downloaded later in the Library Downloader, however not all loop libraries work in the distro version of Ardour ) (y/n): " choice
  case "$choice" in
    y|Y )
      # Replace the URL with the actual link to the file you want to download
      echo "Downloading loops..."
      folder="$HOME/.local/share/sounds/"
backup_or_create_folder "$folder"
      wget https://jmantra.blob.core.windows.net/data/clips.zip
      unzip clips.zip -d $folder
      rm -rf clips.zip
      break
      ;;
    n|N )
      echo "Skipping download."
      break
      ;;
    * )
      echo "Invalid input. Please enter y or n."
      ;;
  esac
done



sudo dnf install yoshimi lv2-swh-plugins ladspa-tap-plugins calf lv2-x42-plugins -y

wget https://github.com/surge-synthesizer/releases-xt/releases/download/1.3.4/surge-xt-x86_64-1.3.4.rpm

sudo dnf -y install surge-xt-x86_64-1.3.4.rpm



sudo dnf -y copr enable patrickl/libcurl-gnutls

sudo dnf -y install libcurl-gnutls --refresh

wget https://codeload.github.com/jmantra/LogicalArdour/zip/refs/heads/main

mkdir LogicalArdour

unzip main -d LogicalArdour


cd LogicalArdour/LogicalArdour-main

#Copying desktop file

sudo dnf -y install guitarix-vst3-0.4-1.fc43.x86_64.rpm


folder="$HOME/.lv2"
backup_or_create_folder "$folder"


cp -rf lv2/* $HOME/.lv2

folder="$HOME/.vst"
backup_or_create_folder "$folder"

folder="$HOME/.vst3"
backup_or_create_folder "$folder"

cp -rf vst3/* "$HOME/.vst3"

folder="$HOME/.ladspa"
backup_or_create_folder "$folder"

cp -rf ladspa/* "$HOME/.ladspa"

sudo mkdir -p /opt/LogicalArdour

sudo cp LogicalArdour.sh /opt/LogicalArdour/LogicalArdour.sh
sudo chmod 755 /opt/LogicalArdour/LogicalArdour.sh

rm -f "$HOME/.local/share/applications/LogicalArdour.desktop"
sudo cp LogicalArdour.desktop /usr/share/applications/LogicalArdour.desktop
sudo chmod 644 /usr/share/applications/LogicalArdour.desktop
if command -v update-desktop-database >/dev/null 2>&1; then
  sudo update-desktop-database /usr/share/applications
fi

sudo cp -a resources/. /opt/LogicalArdour/
chmod_opt_binaries
sudo rm -rf /opt/LogicalArdour/mma
sudo cp -a mma /opt/LogicalArdour/mma

sudo cp -rf samples/* /opt/LogicalArdour

wget https://jmantra.blob.core.windows.net/data/mscore

sudo cp mscore /opt/LogicalArdour

sudo chmod 755 /opt/LogicalArdour/mscore

sudo cp -rf mda.lv2/ /usr/lib/lv2

sudo cp -rf gx/* /usr/lib/lv2

sudo dnf install -y webkit2gtk4.1-devel cargo rustc pkgconf-pkg-config
if [ -f score-editor/Cargo.toml ]; then
  cargo build --release --no-default-features --manifest-path score-editor/Cargo.toml
  sudo cp score-editor/target/release/score-editor /opt/LogicalArdour/score-editor
  sudo chmod 755 /opt/LogicalArdour/score-editor
fi
if [ -f soundfont-browser/Cargo.toml ]; then
  cargo build --release --bin genre-browser --manifest-path soundfont-browser/Cargo.toml
  sudo cp soundfont-browser/target/release/genre-browser /opt/LogicalArdour/genre-browser
  sudo chmod 755 /opt/LogicalArdour/genre-browser
fi
chmod_opt_binaries

folder="$HOME/.config/LogicalArdour/ardour8"
backup_or_create_folder "$folder"

cp -rf ardour8/*  $folder

folder="$HOME/.config/guitarix"
backup_or_create_folder "$folder"

cp -rf guitarix/*  $folder

folder="$HOME/.config/MuseScore"
backup_or_create_folder "$folder"

cp MuseScore3.ini $HOME/.config/MuseScore
cp MuseScore2.ini $HOME/.config/MuseScore

for file in $HOME/.config/LogicalArdour/ardour8/*; do
    if [ -f "$file" ]; then
        awk -v home="$HOME" '{gsub("/home/justin", home); print}' "$file" > tmp && mv tmp "$file"
    fi
done
for file in $HOME/.config/LogicalArdour/ardour8/route_templates/*; do
    if [ -f "$file" ]; then
        awk -v home="$HOME" '{gsub("/home/justin", home); print}' "$file" > tmp && mv tmp "$file"
    fi
done
for file in $HOME/.config/MuseScore/*; do
    if [ -f "$file" ]; then
        awk -v home="$HOME" '{gsub("/home/justin", home); print}' "$file" > tmp && mv tmp "$file"
    fi
    done


#DIR=$(find /opt -maxdepth 1 -type d -name "Ardour-*" | sort -V | tail -n 1)

cd "$HOME/Downloads"


rm -rf LogicalArdour/*


# Prompt the user for confirmation
read -p "In order for everything to work properly it is highly reccommended you restart your computer? Do you want to restart the computer? (y/n): " answer

# Check the user's response
if [[ "$answer" =~ ^[Yy]$ ]]; then
    echo "Restarting the computer..."
    sudo shutdown -r now
else
    echo "Restart canceled."
fi






