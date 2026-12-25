# runcat-gpu-metrics

[한국어](README.ko.md)

Shows Apple Silicon GPU usage, temperature, power, clock and memory on a Custom Metrics card in [RunCat Neo](https://github.com/runcat-dev/RunCatNeo). No `sudo` needed. This is not an official RunCat project.

RunCat Neo's own [GPU sample](https://github.com/runcat-dev/RunCatNeo/tree/main/docs/samples/gpu) shows usage and memory with no extra tools. Use this one if you also want temperature, power and clock, which it reads through [macmon](https://github.com/vladkens/macmon).

## Install

```sh
brew install scbang/tap/runcat-gpu-metrics
runcat-gpu-metrics --once
```

1. In RunCat Neo, open Settings → Metrics → Custom Metrics, add a source, press `⌘⇧G` and choose `~/.runcat/gpu.json`.
2. When the card appears, run `brew services start runcat-gpu-metrics`. It then starts at every login.
3. To show usage in the menu bar, turn the source on in the Metrics Bar.

### From source

Install from a checkout instead. Use one method only, because both write to the same file.

```sh
brew install macmon
./install.sh
```

1. In RunCat Neo, open Settings → Metrics → Custom Metrics, add a source, press `⌘⇧G` and choose `~/.runcat/gpu.json`.
2. When the card appears, run `./install.sh --start`. It then starts at every login.
3. To show usage in the menu bar, turn the source on in the Metrics Bar.

Do not delete `gpu.json`. RunCat remembers that exact file, so you would have to add the source again. The official sample writes to the same path; run only one of them.

## Settings

Set these under `EnvironmentVariables` in the LaunchAgent plist.

| Variable | Default | Meaning |
|---|---|---|
| `RUNCAT_GPU_INTERVAL` | follows RunCat | Update interval in seconds |
| `RUNCAT_GPU_POWER_MAX` | 100 | Full scale of the power bar (W) |
| `RUNCAT_GPU_TEMP_MAX` | 100 | Full scale of the temperature bar (°C) |
| `RUNCAT_GPU_FREQ_MAX` | 1620 | Full scale of the clock bar (MHz) |

The defaults match the peaks of an M5 Max with a 40-core GPU. Adjust them for other chips.

## Check and remove

```sh
./test-update-gpu.sh
launchctl bootout gui/$(id -u)/dev.runcat.gpu-metrics
rm ~/Library/LaunchAgents/dev.runcat.gpu-metrics.plist
```

## License

[MIT](LICENSE)
