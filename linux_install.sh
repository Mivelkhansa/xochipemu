run_privileged() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v doas >/dev/null 2>&1; then
        doas "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        echo "Error: root privileges required." >&2
        exit 1
    fi
}


zig build -Doptimize=ReleaseSafe && run_privileged install -Dm755 zig-out/bin/xochipemu /usr/local/bin/xochipemu
