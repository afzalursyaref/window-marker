# Window Marker

Aplikasi menu bar macOS untuk **menandai (mark) window aplikasi** dengan label, lalu switch ke window mana saja cukup dari topbar, shortcut, atau Spotlight-style switcher.

Cocok untuk power user yang bolak-balik antara banyak window (mis. multiple tab Chrome SIPD, beberapa file Excel, browser + email + dokumen) dan capek hunting window via Mission Control / Cmd+Tab.

## Fitur utama

- 🏷️ **Mark window** — beri label custom ke window mana aja (mis. "Dashboard SIPD", "Email kabid", "Realisasi 2024")
- 🍎 **Menu bar dropdown** — semua mark muncul di topbar, klik = window langsung fokus (auto un-hide / un-minimize)
- ⚡ **Quick-mark** — `⌃⌥M` dari mana aja: tangkap window aktif sekarang, kasih label, done. Tanpa buka picker
- 🔍 **Spotlight-style switcher** — `⌃` `, overlay tengah layar dengan search + thumbnail + Cmd+Tab cycle
- 📁 **Group / folder** — kelompokkan mark per konteks (Kerja, Personal, Project X), filter aktif via menu bar atau cycle `⌃⌥]` `⌃⌥[`
- 💾 **Persistence + smart rebind** — mark tetap ada antar restart app/Mac. Saat target app dibuka kembali, mark auto-rebind ke window yang cocok berdasar bundle ID + judul
- ⌨️ **Auto-numbered shortcut** — 9 mark teratas otomatis dapet `⌘⌥1`–`⌘⌥9`. Reorder = shortcut ikut pindah
- 📌 **Floating mini-bar** — bar kecil melayang di atas semua window (opsional), klik icon = fokus mark
- 🖥 **Multi-monitor aware** — badge "Display 2" di mana-mana; highlight border di window terpilih
- 🚀 **Launch at login** — auto-start saat Mac nyala (toggle di Preferences → Umum)

## Cheat sheet shortcut

| Shortcut | Aksi |
|---|---|
| **⌃⌥M** | Quick-mark window aktif (overlay kecil → label → Enter) |
| **⌘⇧M** | Buka picker — pilih window dari list |
| **⌃ `** | Buka switcher — Spotlight-style + Cmd+Tab cycle |
| **⌘⇧,** | Buka Preferences |
| **⌃⌥]** | Cycle ke grup berikutnya (HUD overlay muncul) |
| **⌃⌥[** | Cycle ke grup sebelumnya |
| **⌘⌥1**–**⌘⌥9** | Auto-shortcut: jump langsung ke mark ke-1 sampai ke-9 (sesuai urutan di Preferences) |

Semua shortcut bisa diganti di **Preferences → tab Shortcut**.

### Switcher (saat overlay terbuka)

| Tombol | Aksi |
|---|---|
| **← / →** | Pindah selection antar mark |
| **Type** | Search filter mark |
| **↩** | Buka window terpilih |
| **⎋** | Tutup switcher |
| **Tahan ⌃ + tap `** | Cycle ke mark berikutnya (Cmd+Tab style) — lepas ⌃ untuk commit |
| **Tahan ⌃⇧ + tap `** | Cycle mundur |

## Setup pertama kali

### 1. Install

App ada di:
```
/Applications/WindowMarker.app
```

Klik dua kali untuk launch. Akan muncul icon `macwindow.on.rectangle` di topbar (kanan atas, di sebelah jam). App tidak punya Dock icon.

### 2. Beri izin Accessibility (wajib)

Saat pertama dijalankan, macOS akan prompt:

1. Buka **System Settings → Privacy & Security → Accessibility**
2. Aktifkan toggle untuk **WindowMarker**

Tanpa izin ini, app tidak bisa memfokuskan window aplikasi lain.

### 3. Beri izin Screen Recording (untuk thumbnail)

Saat buka switcher (`⌃ ``) pertama kali, macOS akan prompt Screen Recording:

1. Buka **System Settings → Privacy & Security → Screen & System Audio Recording**
2. Aktifkan toggle untuk **WindowMarker**
3. Quit + relaunch app

Tanpa izin ini, switcher tetap jalan tapi card-nya cuma tampil icon app (tanpa thumbnail window).

### 4. Mulai mark window

**Cara cepat:** lagi liat window yang mau di-mark? Tekan `⌃⌥M` → ketik label → Enter. Done.

**Cara biasa:** klik icon menu bar → **"Mark Window Baru…"** → pilih window dari list → kasih label → klik Mark.

## Workflow harian

### Setup awal (sekali)
1. Buka Preferences (`⌘⇧,`) → tab **Umum** → toggle ON **"Jalankan otomatis saat login"** + **"Tampilkan floating mini-bar"** (kalau mau)
2. Tab **Grup** → bikin grup sesuai konteks: "Kerja SIPD", "Personal", dll
3. Mark beberapa window (Quick-mark `⌃⌥M` paling cepet) → pas mark, pilih grup di dropdown

### Hari-hari
- **Pindah ke window favorit:** `⌘⌥1`, `⌘⌥2`, dst (auto-shortcut sesuai urutan)
- **Lupa shortcut?** Buka switcher `⌃ `` → arrow / search → Enter
- **Banyak mark, mau filter:** `⌃⌥]` cycle ke grup yang lagi dipakai
- **Window baru di app yang sama:** auto-rebind dalam 1.5 detik (atau langsung pas klik mark)

## Manage marks

### Preferences → Marks
- **Drag baris ≡** untuk reorder (auto-shortcut ikut pindah)
- **Klik label** → edit langsung
- **Klik icon app** → cuma tampilan, gak bisa diubah (mengikuti app target)
- **Klik shortcut pill** → popover untuk set shortcut khusus (override auto)
- **Klik chip 📁 grup** → menu pilih grup
- **Trash 🗑** → hapus mark permanen

### Preferences → Grup
- **Add card di atas** → pilih icon (klik 📁 → grid 30 SF Symbol) + nama → Tambah
- **Klik icon di row** → ganti icon grup
- **Klik nama** → rename
- **Trash** → hapus grup (mark di dalamnya jadi "Tanpa grup", gak hilang)

## Troubleshooting

### Mark di-klik tapi window tidak fokus
Cek izin Accessibility. Buka System Settings → Privacy & Security → Accessibility → toggle WindowMarker harus aktif.

Kalau toggle udah ON tapi tetap gak respon (biasanya setelah rebuild dari source):
- Hapus entry WindowMarker di list
- Quit + relaunch app
- Drag `WindowMarker.app` dari `/Applications` ke list, atau pakai tombol `+`
- Toggle ON

Atau via terminal:
```bash
killall WindowMarker
tccutil reset Accessibility com.afzalursyaref.WindowMarker
open /Applications/WindowMarker.app
```

### Switcher tidak tampil thumbnail
Butuh **Screen Recording permission**. System Settings → Privacy & Security → Screen & System Audio Recording → enable WindowMarker → quit + relaunch.

Tanpa permission, fallback ke icon app — switcher tetap fungsional, cuma kurang visual.

### Mark "tidak aktif" tidak auto-rebind
- Tunggu sampai 3 detik setelah app target dibuka
- Periodic check tiap 1.5 detik untuk app yang udah jalan (kalau user buka window baru)
- Manual rebind: buka Preferences → tab Marks → klik tombol search 🔍 di row unbound → pilih window baru

### Shortcut tidak respon
- Cek Preferences → tab Shortcut: shortcut tampil bener gak?
- Coba tekan langsung di app lain (bukan Window Marker yang lagi fokus)
- Bentrok dengan shortcut sistem / app lain? Ganti ke kombinasi lain
- Default `⌃ `` (Control + backtick) — kalau backtick susah, ganti ke `⌥Space` atau yang lain

## Build dari source

### Prasyarat
- macOS 14+
- Xcode 15+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) — `brew install xcodegen`

### Build & install
```bash
git clone <repo-url>
cd window-marker
xcodegen generate
xcodebuild -project WindowMarker.xcodeproj \
  -scheme WindowMarker \
  -configuration Release \
  -derivedDataPath build \
  -destination 'platform=macOS' \
  build

# Install
killall WindowMarker
cp -R build/Build/Products/Release/WindowMarker.app /Applications/
open /Applications/WindowMarker.app
```

### Catatan dev
App pakai **ad-hoc code signing** (`-`). Tiap rebuild = signature baru → macOS reset Accessibility permission. Untuk dev, tiap rebuild biasanya perlu:

```bash
killall WindowMarker
tccutil reset Accessibility com.afzalursyaref.WindowMarker
```

Solusi permanen: sign dengan Developer ID certificate (butuh Apple Developer Program, $99/tahun).

Screen Recording permission tidak ke-reset tiap rebuild — TCC kebijakannya lebih lenient untuk kategori itu.

## Struktur project

```
window-marker/
├── project.yml                       # XcodeGen spec
├── README.md
├── Resources/
│   └── Info.plist                    # LSUIElement = true
└── Sources/
    ├── App/
    │   ├── WindowMarkerApp.swift     # @main entry
    │   ├── AppDelegate.swift         # NSApp lifecycle
    │   ├── StatusBarController.swift # NSStatusItem + dynamic NSMenu
    │   └── HotkeyCoordinator.swift   # Bind global + per-mark + auto-numbered hotkeys
    ├── Models/
    │   ├── WindowInfo.swift
    │   ├── MarkedWindow.swift        # MarkedWindow + PersistedMark + PersistedState + ActiveGroupFilter
    │   └── MarkGroup.swift
    ├── Services/
    │   ├── WindowEnumerator.swift    # CGWindowList + screen index helper
    │   ├── WindowFocusController.swift # AXUIElement raise + activate
    │   ├── WindowMonitor.swift       # Periodic prune + rebind
    │   ├── WindowHighlighter.swift   # Glowing border overlay
    │   ├── WindowThumbnailCache.swift # CGWindowListCreateImage cache
    │   ├── MarkStore.swift           # ObservableObject + persistence + smart focus
    │   ├── MarkPersistence.swift     # Codable load/save + smart matching
    │   ├── HotkeyManager.swift       # Carbon RegisterEventHotKey wrapper
    │   ├── KeyCodeMap.swift          # Key code ↔ string
    │   └── LoginItemManager.swift    # SMAppService wrapper
    └── UI/
        ├── WindowPickerView.swift    # SwiftUI picker (mark + rebind mode)
        ├── QuickMarkPrompt.swift     # Inline label prompt for ⌃⌥M
        ├── SwitcherView.swift        # SwiftUI switcher cards + state
        ├── SwitcherWindow.swift      # NSPanel + Cmd+Tab cycle monitor
        ├── PreferencesView.swift     # 4-tab Preferences (Marks/Grup/Umum/Shortcut)
        ├── HotkeyRecorder.swift      # NSView-based shortcut recorder
        ├── HUDOverlay.swift          # macOS volume-style HUD
        ├── MiniBarView.swift         # SwiftUI mini-bar content
        ├── MiniBarWindow.swift       # Always-on-top NSPanel
        └── FloatingPanelWindow.swift # HostingWindowController helper
```

## Lisensi
Personal project — gunakan bebas, tanpa garansi.
