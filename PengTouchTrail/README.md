# 鹏の触摸轨迹

作者：Pgg。基于 MIT 许可的 [Touch-Viz](https://github.com/owngoal-dev/Touch-Viz) 固定提交 `1b536314d4b10fbb7949f0a532671c6c0c98a29e` 的 SpringBoard 事件转发思路开发。

## 当前状态
本项目是本地开发候选，未发布、未安装至设备、未完成任何机型的实机验收。目标系统 iOS/iPadOS 15.0–17.3.1，架构 arm64/arm64e，Rootless/RootHide。此范围不是「全机型已验证」承诺；设备必须已有能在该系统注入 SpringBoard 的越狱/Bootstrap，插件不能让原本不支持越狱的设备获得越狱能力。

## 功能目标
- 系统级触点、随时间衰减的拖尾、多指分色；不改变或合成真实输入。
- 聚焦、水母、小虎、星光四种原创样式，受限 GIF 导入与调速。
- 仅录屏/镜像显示、暂停、应用黑名单、场景预设和通用手势字幕。
- 中文设置、原创图标、中文商城介绍、控制中心开关。

## 开发与构建
`python3 scripts/verify-source.py` 做静态合同/资源检查；`python3 scripts/compile-local.py --sdk /path/to/iPhoneOS.sdk` 做双架构对象编译（不是链接、签名或设备运行验证）。

正式 DEB 应由安装完整 Theos/签名工具的 macOS 环境分别运行：
```
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
make clean package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide
```
RootHide 应使用官方 `roothide/theos` 工具链，不能把 Rootless 包仅改名充当 RootHide。不得在未完成产物检查前称可安装。

## 安全与隐私
触点仅驻留内存，不上传、不写坐标日志、不读取键盘文本。锁屏/身份未知等不确定状态须关闭显示。即便如此，触点仍可能泄露 PIN/手势，请在敏感输入前暂停，勿以此作为密码保护工具。

素材由本项目绘制，不打包参考视频中的第三方 GIF。布局/行为参考用户提供的截图和视频，不宣称第三方品牌授权或像素级一致。

许可、来源和兼容性验收要求见 `NOTICE.md`、`licenses/`、`docs/DEVICE-ACCEPTANCE.md`。商城文案见 `docs/`，HTML 演示在 `preview/index.html`，不等同真实注入运行。
