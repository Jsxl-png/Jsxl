# PengLiveWallpaper · iOS 16 rootless

独立的照片 / 视频壁纸 tweak。根目录的 PengCCIcons 项目保持原样；本目录单独编译、安装。

## 功能
- 锁屏、主屏分别选择照片或视频，分别启用，总开关默认关闭。
- 系统 PHPicker 选择器（无需授予整个照片库权限），支持 iCloud 素材下载；失败不会覆盖原选择。
- 视频 AVQueuePlayer + AVPlayerLooper 静音循环，Aspect Fill 裁剪；不申请音频会话、不阻止自动息屏。
- 照片按方向缩放至最长边 2560px 后存储 JPEG；GIF/Live Photo 仅作为静态照片处理，不支持 GIF 动画或 Live Photo 配对视频提取。
- 仅往系统壁纸视图添加不接收触摸的子视图，不创建全屏前景窗口，不移除或修改图标、时钟、解锁控件。
- 关闭开关或清除选择移除自定义视图，恢复系统原壁纸；设置通过 Darwin 通知即时刷新。

## 安装 / 使用
1. 从 GitHub Actions 的 `PengLiveWallpaper-rootless-ios16` artifact 下载 deb，解压 artifact ZIP 后用 Sileo / Zebra 安装。
2. 依赖 iOS **16.x rootless** 越狱、ElleKit、PreferenceLoader；rootful / roothide 不在支持范围。
3. 安装后由越狱工具执行一次重新启动 SpringBoard / 用户空间重启（不是必须完整重启设备）。
4. 设置 → **鹏 · 视频照片壁纸**，为每个屏幕选择素材，再打开总开关和此屏开关。
5. 先使用系统普通照片壁纸测试；建议短的 1080p H.264 MP4，视频最大 512 MB，原始图片最大 100 MB。照片会降低分辨率以限制 SpringBoard 内存。

## 持久导入与隐私
- 素材位于 `/var/mobile/Library/PengLiveWallpaper`，不是 Photos provider 的临时 URL；在 `loadFileRepresentation` completion 返回前先同步复制。
- 随机 UUID 文件名；导入/解码/可播放性检查成功后才原子更新设置，之后删除该屏旧素材。取消或失败保留原选择。
- 素材目录权限 0700、文件和设置 0600，供同为 mobile 的 Settings 和 SpringBoard 读取；无需也不应设成 0777。
- 文件保护使用 `CompleteUntilFirstUserAuthentication`，重启后第一次解锁前可能不能读取，不支持绕过系统文件保护。
- 设置路径 `/var/mobile/Library/Preferences/com.peng.livewallpaper.plist`，不添加 rootless 前缀（mobile 用户数据不在 `/var/jb`）。
- 不上传素材。卸载 deb 默认保留用户选择；如需彻底清除，先在设置清除两个选择，再卸载，并手动移除上述两个路径。若设置进程在导入中被杀，可能留下 `.import-*` 未引用文件，可在关闭插件后手动删除。

## 生命周期与限制（重要）
这不是 Apple 官方壁纸 API：iOS 16 的 PosterBoard / PaperBoard 私有结构会随系统版本、越狱环境和壁纸类型变化。**没有真机测试，编译成功不代表所有 iOS16 设备运行兼容。**

使用 `SBWallpaperController -_wallpaperViewForVariant:`（0 锁屏、1 主屏）寻找现有壁纸宿主，`SBLockScreenManager -isUILocked` 判断屏幕类型；宿主不存在时安全退出，不降级为覆盖前景 UI 的窗口。参考公开运行时头文件：
- https://github.com/nst/iOS-Runtime-Headers/blob/master/PrivateFrameworks/SpringBoardFoundation.framework/SBFWallpaperView.h （旧壁纸视图语义参考，不直接 hook 此旧类）
- https://github.com/MTACS/iOS-17-Runtime-Headers/blob/main/PrivateFrameworks/SpringBoard.framework/SBWallpaperController.h （现代接口参考，不构成 iOS16 真机验证）

视频仅在显式启用后每 0.75 秒进行保守可见性检查；没有任何 SpringBoard hooks。屏幕关闭、宿主隐藏/离屏、主屏被应用覆盖、切换器、低电量或严重过热时暂停；未知屏幕状态不播放。额外在亮度低于 0.05 或 SpringBoard 非 active 时暂停，仍不构成 AOD 真机验证。关闭总开关会销毁计时器、播放器、视图和协调器；启动构造函数只登记通知，UIApplicationDidFinishLaunchingNotification 后延迟两秒才读取是否启用。

**已知边界**：
- 新式海报、天气/天文/深度壁纸可能在别的场景进程渲染，宿主隐藏或素材被覆盖，需真机按系统小版本适配；不会注入 PosterBoard 进程。
- 上锁状态与锁屏下拉展示并非完全相同，未解锁的锁屏与正常主屏是主要目标；主屏下拉通知中心、相机、Control Center、编辑器、旋转/缩放过渡、Always-On Display 不保证完美同步。AOD 若系统仍报告 screenIsOn，不能保证完全停止，建议关闭 AOD 测试。
- 系统仍基于原壁纸计算前景颜色/模糊缓存，不重写系统数据库或采样服务；可能需要手动选合适明暗的系统壁纸以确保文字清楚。
- 没有自定义裁剪、DRM、音频播放、视频转码、自动降低视频帧率或多屏支持。高分辨率 / HDR / 非系统解码格式可能失败或耗电。
- 只在 Settings 正常完成导入后切换屏幕；不保证 Settings 被系统杀死时的后台导入。

## 本地构建
安装 Theos、macOS Xcode Apple clang 与 **iPhoneOS16.5.sdk**（包含 Preferences 私有 framework stub）。不要使用旧 LLVM11 Linux 工具链编译 iOS16 arm64e：1.0.0 的 arm64e slice 标记为 subtype `0x00000002`（旧 ABI）；Apple clang 的现代版本应为 `0x80000002`：

```sh
cd PengLiveWallpaper
export THEOS=/path/to/theos
make clean package FINALPACKAGE=1
# 可选，已配置 THEOS_DEVICE_IP 后安装并重启 SpringBoard：
make install
```

目标 iOS16.0，SDK16.5，arm64 + arm64e；deb 的 rootless 架构字段为 `iphoneos-arm64`（不等于只含 arm64 单架构）。可检查文件命令输出确认两个 slice。

## GitHub Actions
仓库 `.github/workflows/build-livewallpaper.yml` 在 main 相关路径 push 或手动运行时构建，使用 `macos-15-intel`、Xcode Apple clang，无需自托管 runner、开发者证书或新增 secret；仅授予 `contents: read`。固定 Theos 与 SDK revision。严格验证两个 slice、现代 arm64e ABI 标志、代码签名、系统依赖及 rootless 路径。不会构建或修改 PengCCIcons，也不会自动修改 Sileo Packages / Release 索引。Artifact 保留30天。

## 1.0.1 安全模式修复说明
用户报告 iPhone14 Pro / iOS16.3 / Dopamine 在安装后首次注销、尚未开启插件时即进入安全模式；暂无崩溃日志。已证实旧包有旧 arm64e ABI 标志，且有 CydiaSubstrate 硬加载依赖及不安全的无条件 hooks、预启动 UIKit 初始化路径。**不能在没有崩溃栈时确认哪一项造成该设备崩溃。**

1. Apple clang 重新编译现代 arm64e，非只关闭插件规避。
2. 移除全部 Logos hooks / %orig，改为普通注入库，消除 CydiaSubstrate / MSHookMessageEx 依赖；仍由 Dopamine ElleKit 注入 SpringBoard。
3. 私有 API 先校验返回值和参数编码，再用 NSInvocation 调用；无 objc_msgSend 强制函数指针转换；缺接口就不绘制。
4. SpringBoard 类名使用长版本前缀，避免短 PLW 类名与其他 tweak 冲突。
5. 新装关闭；升级保留选择但忽略旧 enabled=YES，须在新版设置重新显式开启 safetyRevision=101。关闭时零协调器/计时器/UI/播放器。
6. 保留锁屏/主屏独立照片与视频 PHPicker、持久导入、静音循环和停用还原；并非空实现。

恢复顺序：安全模式下先卸载1.0.0并注销，确认正常桌面，再安装1.0.1并注销；首次不开启，验证稳定后先试普通照片，再短H.264视频。若仍进入安全模式，不要反复注销，停用/卸载本插件并导出完整 SpringBoard .ips。编译、静态及二进制检查不能代替真机运行验证。

## 建议真机验收
- 安装后关总开关无变化；开启后两屏不同照片和视频正确，清除/停用还原。
- 分别验证本地照片、iCloud 下载、取消、坏素材、超大文件、重复更换与重启后素材仍在。
- 图标点击、滑动解锁、Face ID、时钟/通知操作不受遮挡。
- 息屏、锁/解锁、打开应用/切换器、低电量/过热状态下观察 CPU/GPU 与播放器暂停；恢复后继续循环，无声音。
- 不同 iOS16 小版本、普通壁纸 / 新式海报分别记录宿主类、层级、显示问题；不兼容时关闭插件，不盲目改成全屏顶层窗口。
