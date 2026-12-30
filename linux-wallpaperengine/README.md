# linux-wallpaperengine con reproductor

`player.patch` va sobre el commit `a0ddce58` de
[Almamu/linux-wallpaperengine](https://github.com/Almamu/linux-wallpaperengine).
Hace que el fondo muestre la carátula, el título y el artista de lo que suena.
Lo usa `bin/.local/bin/fondo-animado`, que sin esta versión cae a la de AUR.

```bash
git clone https://github.com/Almamu/linux-wallpaperengine.git ~/.local/src/linux-wallpaperengine
cd ~/.local/src/linux-wallpaperengine
git checkout -b fondo-animado a0ddce58
git submodule update --init --recursive
git apply ~/dotfiles/linux-wallpaperengine/player.patch
cmake -B build -S . -DCMAKE_BUILD_TYPE=Release -Wno-dev \
    -DCMAKE_INSTALL_PREFIX="$HOME/.local/opt/linux-wallpaperengine" \
    -DCMAKE_C_FLAGS=-Wno-builtin-macro-redefined \
    -DCMAKE_CXX_FLAGS=-Wno-builtin-macro-redefined
cmake --build build -j"$(nproc)"
cmake --install build
# Opcional: de 1,5 GB a unos 370 MB
strip --strip-unneeded ~/.local/opt/linux-wallpaperengine/{libcef,liblinux-wallpaperengine-lib}.so
```

El fondo no está en el repo: vive en la carpeta `myprojects` de Wallpaper Engine.
