# 映色试用素材

## 第一次试色

1. 解压后把 `Studio-SLog3.mp4` 单独拖入映色。检查「当前 LUT」是否显示「视频内嵌」和 `01_Neutral.cube`。
2. 左右拖动分界线，对照橘子的颜色、镜头的暗部和色卡下排的灰阶。
3. 按 ⌘S 将内嵌色表提取到其他目录。它应当和 `LUTs/01_Neutral.cube` 完全一致。
4. 点「更换 LUT」，或把其他 .cube 文件逐个拖入。每次只使用一张。想带着颜色导出整段视频，按 ⌘E。

在其他剪辑软件里使用时，按 S-Log3 / S-Gamut3.Cine 处理输入。六张色表都已包含向 SDR 的转换。请避免再叠加自动 Log 还原、另一张还原 LUT 或重复套色。

## 样片规格

原创 Blender 三维静物。画面包含相机、橘子和手工配色的色卡，适合比较颜色、灰阶和层次。色卡只用来做视觉对比。片中没有人物、个人原片、录音或相机序列号。

- 5 秒，1920 × 1080，24 fps，120 帧，无声，无字幕。
- MP4，HEVC Main 10，10 位 4:2:0，视频范围。容器的通用颜色标签为 BT.709，解码后 RGB 按 S-Log3 / S-Gamut3.Cine 解释。
- 将三维渲染得到的线性 RGB 转为 S-Gamut3.Cine，再按 S-Log3 编码。转移函数和原色坐标来自 [Sony 技术说明第 7–8 页](https://www.sony.jp/ls-camera/knowledge/pdf/TechnicalSummary_for_S-Gamut3Cine_S-Gamut3_S-Log3_V1_00.pdf#page=7)。
- 测试文件的 MP4 元数据中带有压缩的完整色表。它用于测试映色的读取逻辑，不能代表 Sony 所有机型的实际封装方式。播放器转码或重新封装可能移除该数据，请直接使用下载的 MP4。

## 六份原创 3D LUT

均为 33 × 33 × 33 的 .cube，输入为 S-Log3 / S-Gamut3.Cine，输出面向 BT.709 原色的 SDR 显示。可在映色及支持 3D CUBE 的软件中测试。

| 文件 | 观察重点 |
| --- | --- |
| [01_Neutral.cube](LUTs/01_Neutral.cube) | 自然还原。先看灰阶和白色花瓶，以此作为其余风格的参照。 |
| [02_Honey.cube](LUTs/02_Honey.cube) | 暖蜂蜜。木纹偏金黄，橘子更暖。 |
| [03_CoolMist.cube](LUTs/03_CoolMist.cube) | 冷雾。蓝色阴影抬高，饱和度降低。 |
| [04_TealAmber.cube](LUTs/04_TealAmber.cube) | 青橙。观察青色机身和橙色高光的分离。 |
| [05_Rose.cube](LUTs/05_Rose.cube) | 柔玫瑰。花瓶和暗部带有淡粉色。 |
| [06_Silver.cube](LUTs/06_Silver.cube) | 银盐黑白。去掉彩色，对比色卡的灰阶。 |

原创测试素材和色表随附 MIT 许可。映色是独立项目，色表由项目提供的算法生成，未包含 Sony 原厂 LUT。

[浏览器试色](https://qihang960812-netizen.github.io/yingse-lut-export/studio.html) · [映色源码及构建步骤](https://github.com/qihang960812-netizen/yingse-lut-export)
