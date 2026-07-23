mkdir -p build && meson setup build --buildtype=release > /dev/null 2>&1
ninja -C build
