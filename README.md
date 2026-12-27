# 橙序 ORANGEA · 一棵长在汇编里的橙树

**🌐 GitHub Pages：<https://guoyunfeifeifei.github.io/asm-orange-tree-pages/>**
**⚡ jsDelivr 备用镜像（同一构建，镜像仓库）：<https://cdn.jsdelivr.net/gh/guoyunfeifeifei/asm-orange-tree-site@main/index.html>**

> **只画这棵树。** 没有界面、没有文字浮层、没有草丛野花、没有远景果园，也没有任何第二主体。
> 一棵由手写 x86-64 汇编逐顶点生成的瓦伦西亚甜橙，单独站在一束午后暖光里。

![橙序 · 全株](preview/hero.png)

| 全株 HERO | 橙果特写 FRUIT |
| --- | --- |
| ![全株](preview/hero.png) | ![橙果](preview/fruit.png) |
| **花叶特写 BLOSSOM** | **移动端竖屏 PORTRAIT** |
| ![花叶](preview/blossom.png) | ![移动端](preview/mobile.png) |

---

## 这是什么

- **树的生成**：全部由手写 **x86-64 NASM 汇编**完成。完整生成器在 [`source/src/tree.asm`](source/src/tree.asm)，编译为原生 Win64 程序（无 C 运行时，只链接 `kernel32.lib`），一次运行写出 `ORANGEA1` 二进制流（原始 **58,246,000 字节**）。发布前再用 gzip 压成两个 `tree.bin.gz.p1` / `tree.bin.gz.p2` 分片（各 **10,655,036 字节**，合计 **21,310,072 字节**，36.6%）与 `tree.manifest.json`，由浏览器并行下载、拼接并现场解压回完整流。
- **网页呈现**：[`source/src/main.js`](source/src/main.js)、[`source/src/tree.js`](source/src/tree.js)、[`source/src/shaders.js`](source/src/shaders.js) 用 WebGL2 / GLSL 只负责解码二进制、上光、着色与观察。**不生成任何植物几何。**
- **项目中没有 Python**、没有 C 生成器、没有外部模型或烘焙贴图；构建脚本 `source/build.ps1` 仅用 PowerShell 调用 NASM 与 MSVC 链接器。

### 这棵树（默认种子 `0x5EED2E55`）

| 部位 | 数量 | 三角形（顶点） |
| --- | --- | --- |
| 木质枝干（主干、7 条主枝系、5 级枝系、根颈、侧根与果柄） | 1,370 段 | 115,350（77,250） |
| 叶片（10×5 曲面网格，72 三角形/片） | 10,542 片 | 759,024（527,100） |
| 花萼（每颗果 5 枚） | 415 枚 | 29,880（20,750） |
| 橙果（28×12 纬带 + 两个极点，顶部凹窝/脐窝） | 83 颗（约 1/10 未完全转色） | 55,776（29,050） |
| 橙花（五瓣花冠 + 16–20 枚雄蕊 + 雌蕊） | 95 朵 | 66,500（57,665） |
| 花苞（带纵棱的卵球） | 116 枚 | 7,424（4,408） |
| **合计** | **8 个数据块** | **1,033,954（716,223）** |

`ORANGEA1` 数据块只有 8 个：`WOOD`、`LEAF`、`CALX`、`FRUT`、`BLOS`、`BUDD`（树体几何），以及 `STAT`、`ANCH`（计数与微距机位锚点）。**没有草、野花、落果、远树或背景装饰的数据。**

---

## 操作

- **拖动**：围绕树旋转观察。
- **滚轮 / 双指**：靠近或拉远，可一直推到叶片、橙果与橙花跟前看细节。
- 默认带极慢的自动环绕与微风；按需要可用 URL 参数关闭。

| URL 参数 | 说明 |
| --- | --- |
| `?autorotate=0` | 关闭自动环绕 |
| `?wind=0` | 关闭风动 |
| `?dpr=1` | 固定渲染像素比（默认取设备像素比，上限 2） |
| `?bloom=0` | 关闭轻微高光溢出 |
| `?freeze=1&t=1.4` | 冻结风动时间（截屏用） |
| `?view=hero\|canopy\|fruit\|blossom` | 初始机位（默认 `hero`；微距机位由汇编生成的 `ANCH` 锚点定位） |
| `?tree=...` | 指定另一份 `ORANGEA1` 二进制路径 |

浏览器控制台里的 `window.__orangea` 暴露了测试/截图用的接口：`setView(id, {instant})`、`setAutoRotate(bool)`、`setWind(bool)`、`getStats()`、`getCamera()`、`getAnchors()`。

---

## 汇编里长出了什么

`source/src/tree.asm`（约 7,400 行手写汇编）：

| 章节 | 例程 | 做什么 |
| --- | --- | --- |
| 1 · 标量/向量/随机 | `rng_next`、`powf`、`sinf`、`vec_cross`、`frame_from_dir` | xorshift64* 随机流、x87 浮点、向量与正交标架 |
| 2 · 缓冲与写文件 | `vtx_commit`、`tri_commit`、`write_chunk` | 按 64 字节顶点（位置/法线/UV/颜色/4 个附加量）写入各数据块 |
| 3 · 递归枝系 | `grow_branch`、`grow_trunk`、`grow_roots` | 5 级枝系；树冠受椭球边界约束；环截面扫掠成管；根颈外扩、板根沟与瘤节由 `sin` 项叠加 |
| 4 · 叶与花瓣 | `emit_leaf_geom`、`make_leaf` | 10×5 曲面叶片：沿中脉折叠、弧度下垂、沿叶长扭转与边缘波动；逐顶点有限差分求法线 |
| 5 · 橙果 | `place_fruit`、`emit_fruit_geom`、`emit_calyx`、`emit_stem` | 按冠层深度、果间距与树干距离筛选举果；28×12 纬带果体与顶部凹窝/脐窝；5 枚花萼与果柄 |
| 6 · 花与苞 | `blossom_cluster`、`emit_blossom_geom`、`emit_stamen`、`emit_bud_geom` | 枝梢成簇开花：五瓣碗状花冠、20 枚雄蕊（花丝 + 花药八面体）与雌蕊；带纵棱的卵形花苞 |
| 7 · 命令行与打包 | `main` | 解析种子/输出路径，写文件头、冲刷 8 个块、写 `STAT`/`ANCH`，回填块数 |

## 呈现层：只做光和风

- **光照**：暖色主光（2048 阴影贴图，PCF）自左前上方掠过，冷色天光补光与半球环境光托住暗部。
- **树皮**：沿管周无缝的程序化沟纹、脊状隆起、苔藓与地衣膜；老枝深沟、新梢灰绿。
- **叶片**：GLSL 按 UV 画出中脉、侧脉与细脉，叠上斑驳、叶缘微黄与少量失绿点；双面渲染，背光时叠加透射散射。
- **橙果**：油胞以 84×50 的周期性 Worley 浅坑叠加微颗粒，主要改变粗糙度与法线；底色由转色程度控制。
- **橙花与花苞**：蜡质半透明白瓣、金色花丝与花药、青绿雌蕊；花苞由青绿渐变到奶白。
- **风**：顶点着色器里的多频轻摆；叶、花瓣各自有相位与柔性，枝干与果实保持稳定。
- **后期**：4× MSAA HDR 目标 → 轻微 Bloom → ACES Filmic 色调映射。

---

## 仓库结构

```
asm-orange-tree-pages/
├─ index.html            ← 预构建 GitHub Pages 入口（Vite 产物）
├─ assets/               ← 预构建 JS/CSS
├─ tree.manifest.json    ← 分片清单（rawBytes 58,246,000 · gzBytes 21,310,072）
├─ tree.bin.gz.p1 / .p2  ← 汇编树流的 gzip 双分片（各 10.7 MB，单文件低于 CDN 20 MB 上限）
├─ og-cover.jpg          ← 分享封面（1200×630）
├─ preview/              ← 最终截图（hero / canopy / fruit / blossom / mobile）
├─ .nojekyll
└─ source/               ← 可重新生成整站的全部源码
   ├─ src/tree.asm          ★ 纯 x86-64 汇编生成器（唯一几何来源）
   ├─ src/main.js           场景、机位预设、交互、测试接口
   ├─ src/tree.js           ORANGEA1 解码 → BufferGeometry
   ├─ src/shaders.js        树皮/叶/果/花程序化材质与风
   ├─ src/environment.js    灯光、无缝背景、地面
   ├─ src/style.css         只有 canvas 与轻微暗角
   ├─ src/index.html        源页面（已构建进仓库根目录）
   ├─ scripts/pack-tree.mjs gzip + 双分片 + manifest（dev/build 前自动执行）
   ├─ scripts/shots.mjs     确定性截图
   ├─ scripts/interaction-test.mjs  17 项交互/视觉契约检查
   ├─ build.ps1             NASM → 链接 → public/tree.bin
   ├─ tools/nasm/           随附 NASM 2.16.03（BSD 2-Clause）
   └─ package.json / package-lock.json / vite.config.js
```

---

## 本地运行 / 重新生成

需要 Node.js 20+；重新汇编生成需要 Windows 上的 NASM 与 MSVC 链接器（仓库自带 NASM）。

```powershell
cd source
npm install

# 1) 现场用汇编重新种一棵（默认种子 1592602197 = 0x5EED2E55）
.\build.ps1                          # 写出 source\public\tree.bin
# .\build.ps1 3735928559             # 也可以换种子

# 2) 重新打包站点（prebuild 自动把 tree.bin 压成 gzip 双分片 + manifest）
npm run build                        # 写出 source\dist\

# 3) 把构建产物同步到仓库根目录（即 GitHub Pages 根目录）
Copy-Item .\dist\index.html ..\index.html -Force
Copy-Item .\dist\assets ..\assets -Recurse -Force
Copy-Item .\dist\tree.manifest.json ..\tree.manifest.json -Force
Copy-Item .\dist\tree.bin.gz.p1 ..\tree.bin.gz.p1 -Force
Copy-Item .\dist\tree.bin.gz.p2 ..\tree.bin.gz.p2 -Force
Copy-Item .\dist\og-cover.jpg ..\og-cover.jpg -Force
```

本地预览与测试：

```powershell
cd source
npm run pack         # 首次 dev/preview 前把 public/tree.bin 压成 gzip 分片 + manifest（会自动执行）
npm run preview      # http://127.0.0.1:4188/   （或 npm run dev → 5188）
# 另开一个终端：
npm run shots        # 重新生成 source/screenshots/*.png
npm test             # 17 项检查
```

`npm test` 当前 **17/17 通过**：页面仅有全屏 canvas 且无任何文字/按钮；数据块严格为 `WOOD,LEAF,CALX,FRUT,BLOS,BUDD`；计数与几何预算吻合；默认微风与慢速环绕开启；微距机位落在汇编 `ANCH` 锚点；拖拽旋转与滚轮缩放有效；竖屏 390×844 完整入画；非空白帧采样与零控制台错误。

> 首次打开会并行下载两个 10.7 MB 的 gzip 分片（共 21.3 MB），拼接解压为 58.2 MB 的 `ORANGEA1` 流，再编译实时材质；网络通畅时数秒后出现这棵树。

---

## 许可

- 生成器与呈现代码：可自由阅读、学习与修改。
- `source/tools/nasm`：NASM 2.16.03，BSD 2-Clause，许可见 `source/tools/nasm/nasm-2.16.03/LICENSE`。
