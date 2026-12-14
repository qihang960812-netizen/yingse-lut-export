# 映色 LUT 导出

<p>
  <a href="https://qihang960812-netizen.github.io/yingse-lut-export/"><img alt="映色官网" width="148" height="44" src=".github/links/home.svg"></a>
  <a href="https://qihang960812-netizen.github.io/yingse-lut-export/#film"><img alt="宣传片 56 秒" width="148" height="44" src=".github/links/play.svg"></a>
  <a href="https://qihang960812-netizen.github.io/yingse-lut-export/studio.html"><img alt="在线试色" width="148" height="44" src=".github/links/color.svg"></a>
  <a href="https://qihang960812-netizen.github.io/yingse-lut-export/media/YingSe-Mac.zip"><img alt="下载 Mac 版" width="148" height="44" src=".github/links/download.svg"></a>
</p>

索尼 S-Log3 原片在电脑上看起来发灰？用映色找回拍摄时预览的颜色，对比肤色和暗部，再导出套色视频或单独保存 .cube 色表。

[![点击观看映色 56 秒宣传片](docs/media/poster.jpg)](https://qihang960812-netizen.github.io/yingse-lut-export/#film)

## 用 10 秒实拍试色

打开[网页试色台](https://qihang960812-netizen.github.io/yingse-lut-export/studio.html)，拖动白色分界线。左边是索尼 A7M5 的 S-Log3 原片，右边是「明亮人像」。换成「青橙电影」，把强度调到 65%，看背景和肤色怎么变。

网页可以导入自己的视频和 .cube 文件，在本机完成试色。建议使用新版 Chrome，网页导出 MP4 最高支持 1080p。处理原尺寸视频或多条素材时可以使用 Mac 版。

## 下载与使用

| 资料 | 包含内容 |
| --- | --- |
| [Mac 版与真人样片 · ZIP](https://qihang960812-netizen.github.io/yingse-lut-export/media/YingSe-Mac.zip) | 应用、10 秒 A7M5 口播原片、5 份人像与风格 LUT、中文说明 |
| [产品宣传片 · MP4](https://qihang960812-netizen.github.io/yingse-lut-export/media/yingse.mp4) | 56 秒，配中文旁白。[分章节观看](https://qihang960812-netizen.github.io/yingse-lut-export/#film) · [中文字幕](docs/media/zh.vtt) |
| [内嵌 LUT 测试包 · ZIP](https://qihang960812-netizen.github.io/yingse-lut-export/media/YingSe-SLog3-Kit.zip) | 用于验证提取功能的三维合成 S-Log3 静物样片和 6 份原创 LUT，见[样片说明](Samples/) |
| [官网与常见问题](https://qihang960812-netizen.github.io/yingse-lut-export/#questions) | 相机预览、色表匹配、批量处理与导出格式 |

Mac 版适用于 Apple 芯片，需 macOS 14 或更高版本。应用仅做了本地签名。若系统限制打开，可使用网页试色台，或在本机从源码构建。

### 在 Mac 上套色

1. 把下载包「试用素材」中的 MP4 和「1 明亮人像.cube」一起拖入窗口。这段实拍样片需要手动添加色表。
2. 拖动分界线预览。选择 H.264、10 位 HEVC 或 ProRes 422，点击「导出套色视频」。
3. 如果原片内嵌了完整的 LUT，可以直接提取 .cube。若只记录了色表名称，需要找到对应文件。已写入成片的色彩无法用来还原原始色表。

## 开发与测试

[官网与网页试色台](docs/) · [Mac 源码](Sources/) · [测试](Tests/) · [样片与色表](Samples/)

运行 `python3 -m http.server 8765 --bind 127.0.0.1 --directory docs`，访问 [本机首页](http://127.0.0.1:8765/)。在安装 Xcode 命令行工具的 Mac 上，可从仓库根目录执行以下命令。

```sh
bash build.sh test
bash build.sh test-export
bash build.sh
```

导出测试会在 `.build/verification/` 生成原图、六张套色对照图和一段 H.264 成片。构建后的应用位于 `.build/`。

映色是独立开发的工具，与 Sony 无隶属关系。项目原创代码、合成测试样片及六份原创测试 LUT 沿用 [MIT 许可](LICENSE)。网页使用的 Mediabunny 保留其 [MPL 2.0 许可](docs/Mediabunny-LICENSE.txt)。真人样片、宣传片和随 Mac 版提供的色表不在上述代码许可范围内。
