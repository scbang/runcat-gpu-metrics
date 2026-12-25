# runcat-gpu-metrics

[RunCat Neo](https://github.com/runcat-dev/RunCatNeo)의 Custom Metrics 카드에 Apple Silicon GPU의 사용률·온도·전력·클럭·메모리를 보여 주는 스크립트다. `sudo`가 필요 없다. RunCat 공식 프로젝트가 아니다.

## 설치

```sh
brew install scbang/tap/runcat-gpu-metrics
runcat-gpu-metrics --once
```

1. RunCat Neo의 Settings → Metrics → Custom Metrics에서 소스 추가를 누르고 `⌘⇧G`로 `~/.runcat/gpu.json`을 고른다.
2. 카드가 뜨면 `brew services start runcat-gpu-metrics`를 실행한다. 로그인할 때마다 자동으로 시작한다.
3. 메뉴바에도 표시하려면 Metrics Bar에서 이 소스를 켠다.

### 소스에서 설치

저장소를 내려받아 설치할 수도 있다. 두 방법은 같은 파일에 쓰므로 하나만 쓴다.

```sh
brew install macmon
./install.sh
```

1. RunCat Neo의 Settings → Metrics → Custom Metrics에서 소스 추가를 누르고 `⌘⇧G`로 `~/.runcat/gpu.json`을 고른다.
2. 카드가 뜨면 `./install.sh --start`를 실행한다. 로그인할 때마다 자동으로 시작한다.
3. 메뉴바에도 표시하려면 Metrics Bar에서 이 소스를 켠다.

`gpu.json`은 지우지 않는다. RunCat이 이 파일 자체를 기억하므로 지우면 소스를 다시 등록해야 한다.

## 설정

LaunchAgent plist의 `EnvironmentVariables`로 지정한다.

| 변수 | 기본값 | 뜻 |
|---|---|---|
| `RUNCAT_GPU_INTERVAL` | RunCat 설정을 따름 | 갱신 주기(초) |
| `RUNCAT_GPU_POWER_MAX` | 100 | 전력 막대의 최댓값(W) |
| `RUNCAT_GPU_TEMP_MAX` | 100 | 온도 막대의 최댓값(°C) |
| `RUNCAT_GPU_FREQ_MAX` | 1620 | 클럭 막대의 최댓값(MHz) |

최댓값의 기본값은 M5 Max(40코어 GPU)에서 잰 피크에 맞췄다. 다른 칩에서는 맞춰 바꾼다.

## 동작 방식

사용률과 메모리는 IORegistry의 `AGXAccelerator`에서, 전력·온도·클럭은 [macmon](https://github.com/vladkens/macmon)에서 읽는다. 값이 하나라도 비면 0을 쓰지 않고 직전 값을 남긴다. 파일은 같은 크기로 제자리에 덮어쓴다. 매번 새 파일로 바꾸면 RunCat의 파일 감시가 끊기기 때문이다.

## 점검과 제거

```sh
./test-update-gpu.sh
launchctl bootout gui/$(id -u)/dev.runcat.gpu-metrics
rm ~/Library/LaunchAgents/dev.runcat.gpu-metrics.plist
```

## 버전과 릴리스

버전은 `update-gpu.sh`에 적는다. 새 버전을 낼 때는 이 값을 올리고 `CHANGELOG.md`에 같은 버전의 항목을 쓴다. `main`에 올라가 CI를 통과하면 태그와 GitHub Release가 자동으로 만들어진다.

## 라이선스

[MIT](LICENSE)
