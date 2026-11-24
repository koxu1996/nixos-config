// ClipboardService.qml: clipboard history for ClipboardChip, from cliphist. The cliphist-text
// user service (home/look/quickshell.nix) stores every copied text; the database is in
// /run/user (~/.config/cliphist/config), so history lasts until reboot, 200 clips at most.
// Images (region screenshots, copied pictures) go to their own database through
// cliphist-images (~/.config/cliphist/images): the last 20, so they can't fill /run/user.
// Passwords never get there: wl-paste marks clips offered as x-kde-passwordManagerHint
// (pkee, browsers) sensitive, and cliphist skips those.
// Keep braces out of this header: Quickshell stops looking for `pragma Singleton` at the first one.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: service

    // [{ id, preview, line }], newest first. `line` is cliphist's list line ("id\tpreview"),
    // which `cliphist delete` takes on stdin.
    property var entries: []
    // [{ id, line, file, mime }], newest first: `file` is a decoded copy for the thumbnail.
    property var images: []

    readonly property string imagesConfig: Quickshell.env("HOME") + "/.config/cliphist/images"
    readonly property string thumbDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/run/user/1000") + "/cliphist/thumbs"

    function refresh() {
        if (!lister.running) lister.running = true;
        if (!imageLister.running) imageLister.running = true;
    }

    // Lists the images and decodes the ones without a thumbnail file yet (and drops files of
    // images no longer listed). Prints "id<TAB>file<TAB>list line" per image.
    Process {
        id: imageLister
        command: ["sh", "-c", `
            dir="$1"; cfg="$2"
            mkdir -p "$dir"
            cliphist -config-path "$cfg" list | while IFS= read -r line; do
                id=\${line%%\$(printf '\t')*}
                f="$dir/$id"
                [ -s "$f" ] || printf '%s' "$line" | cliphist -config-path "$cfg" decode > "$f"
                printf '%s\t%s\t%s\n' "$id" "$f" "$line"
                echo "$id" >> "$dir/.keep"
            done
            for f in "$dir"/*; do
                [ -e "$f" ] || continue
                grep -qx "\${f##*/}" "$dir/.keep" 2>/dev/null || rm -f "$f"
            done
            rm -f "$dir/.keep"
        `, "sh", service.thumbDir, service.imagesConfig]
        stdout: StdioCollector {
            onStreamFinished: {
                service.images = text.split("\n").filter(l => l.split("\t").length >= 3).map(l => {
                    const [id, file, ...rest] = l.split("\t");
                    const line = rest.join("\t");
                    const fmt = (line.match(/ (png|jpeg|jpg|gif|webp|bmp) \d+x\d+/) ?? [])[1] ?? "png";
                    return { id: id, file: file, line: line, mime: "image/" + (fmt === "jpg" ? "jpeg" : fmt) };
                });
            }
        }
    }

    Process {
        id: lister
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                service.entries = text.split("\n").filter(l => l.includes("\t")).map(l => {
                    const tab = l.indexOf("\t");
                    return { id: l.slice(0, tab), preview: l.slice(tab + 1), line: l };
                });
            }
        }
    }

    function spawn(argv) {
        Quickshell.execDetached(["systemd-run", "--user", "--scope", "--quiet", "--collect", "--"].concat(argv));
    }

    // Types the clip into the window that gets focus back once the popup has closed (wtype,
    // like the emoji picker), leaving the clipboard as it is.
    function type(entry) {
        // decode takes cliphist's list line ("id\tpreview") on stdin; a bare id fails.
        spawn(["sh", "-c", 'sleep 0.2; printf "%s" "$1" | cliphist decode | wtype -', "sh", entry.line]);
    }

    // An image can't be typed: it goes onto the clipboard and is pasted with Ctrl+V.
    function pasteImage(image) {
        spawn(["sh", "-c", 'sleep 0.2; wl-copy --type "$2" < "$1" && sleep 0.1 && wtype -M ctrl v -m ctrl',
               "sh", image.file, image.mime]);
    }

    function removeImage(image) {
        service.images = service.images.filter(i => i.id !== image.id);
        spawn(["sh", "-c", 'printf "%s" "$1" | cliphist -config-path "$2" delete; rm -f "$3"',
               "sh", image.line, service.imagesConfig, image.file]);
    }

    function remove(entry) {
        service.entries = service.entries.filter(e => e.id !== entry.id);
        spawn(["sh", "-c", 'printf "%s" "$1" | cliphist delete', "sh", entry.line]);
    }

    function clear() {
        service.entries = [];
        service.images = [];
        spawn(["sh", "-c", 'cliphist wipe; cliphist -config-path "$1" wipe; rm -rf "$2"',
               "sh", service.imagesConfig, service.thumbDir]);
    }
}
