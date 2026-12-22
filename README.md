<p align="center"><img src="docs/icon.png" width="128" alt="Owl"></p>

<h1 align="center">Owl</h1>

Keep your agents running and your Mac awake with the lid closed—even on battery.
Unlike `caffeinate` alone, Owl uses a privileged helper to keep working with the lid closed while letting the screen turn off.

<p align="center">
  <a href="https://github.com/yonigottesman/owl/releases/latest/download/Owl.dmg">
    <img src="docs/download-badge.svg" alt="Download Owl" height="56">
  </a>
</p>

<p align="center">macOS 13+ · Apple silicon · Administrator password required on first use</p>

<p align="center">
  <img src="docs/owl-before-1.3.png" width="780" alt="Owl before starting: duration slider with 1, 3, 6, 9 hours, or unlimited time, and battery switches">
  <img src="docs/owl-after-1.3.png" width="780" alt="Owl keeping the Mac awake: amber owl, remaining time, and Turn Off">
</p>

## Command line

The app's executable is also the `owl` command. Link it once:

```sh
sudo mkdir -p /usr/local/bin
sudo ln -sf /Applications/Owl.app/Contents/MacOS/Owl /usr/local/bin/owl
```

```sh
owl on          # the duration selected in the app
owl on 90m      # also 2h, 1h30m or forever; replaces a running session
owl off
owl status      # Awake, 01:12 left
```
