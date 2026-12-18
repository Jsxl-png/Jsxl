# 许可与来源

## 上游 Touch-Viz
本项目的 SpringBoard 系统手势窗口事件转发、实体 Home 键设备触摸流持续发送、透传系统叠加窗口与方向处理，基于或参考：
- 官方仓库 https://github.com/owngoal-dev/Touch-Viz
- 固定提交 `1b536314d4b10fbb7949f0a532671c6c0c98a29e`
- MIT License，Copyright (c) 2024–2026 OwnGoal Studio。

完整上游 MIT 声明见 `licenses/Touch-Viz-MIT.txt`，所参考原文件与 Git blob 校验记录见 `vendor/Touch-Viz/PROVENANCE.json`。该目录是精选参考文本，不是完整 checkout，也不参与编译。

上游 LNTouchVisualizer 文件中的 Joseph/Joe Blau、conopsys 原始版权头均保留，不把这些代码声称为 Pgg 原创。参考代码还保留上游头部原样；不使用上游预编译 Swift 框架、RevealServer 或第三方图库。

## 本项目新增部分
中文品牌「鹏の触摸轨迹」、作者署名 Pgg。设置页、受限 GIF 素材流程、轨迹呈现和打包测试为本项目实现；原创品牌/样式素材来源见 assets/ 内说明和 docs/ 的素材清单。不得以项目署名取代上述上游归属。

用户截图中的「指映 / TraceCue」仅用于说明功能与交互参考，不是本项目产品名，不表示关联或授权。视频中的原 GIF、第三方水母/小虎图形、设备主题、字体、边框均不随包复制。

兼容性声明为开发目标，不作超出实际构建和设备证据的保证。运行时私有 API 依赖于实际系统和越狱注入环境。
