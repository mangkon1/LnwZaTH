# engine/ — LnwZaTH source

This folder holds the whole Rust source of LnwZaTH (the Cargo workspace,
replacement shaders, locales, tools and technical docs). The files a player
needs live one level up (`LnwZaTH.cmd`, `LnwZaTH.ps1`, `LnwZaTH.default.ini`).

## Build (Windows, x86_64-pc-windows-msvc)

Requirements: Rust (the toolchain in `rust-toolchain.toml` is picked up
automatically by rustup), Visual Studio 2022 Build Tools (C++), and a Windows
SDK with `dxc.exe` (or `DXC` pointing at one).

```powershell
cd engine
cargo build --release -p larp      # produces target\release\LnwZaTH.exe
```

Or simply run `..\build-LnwZaTH.cmd`, which builds and copies `LnwZaTH.exe`
and the compiled replacement shaders into `..\bin\`.

The package/crate names stay `larp*` on purpose: only the produced program and
user-facing strings are renamed, so the build graph is unchanged.

`.larp-root` marks this folder as the source tree: the program refuses to
write caches or game-derived data anywhere inside it. The launcher keeps
`cache\`, `data\` and `logs\` at the top level of the repository, outside
`engine\`.

Technical reference: `docs/environment-variables.md`,
`docs/troubleshooting-and-crashes.md`, `docs/faq.md`.
