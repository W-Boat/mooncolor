# moonflow 回归

需要 Python、lupa（LuaJIT 2.1）、月读源码及 KOReader 源码。

设置 MOON_TEST_SOURCE 为包含 book.koplugin 和 tests 的月读源码根目录；
KOREADER_TEST_SOURCE 指向 KOReader/frontend，使用真实 HorizontalGroup、VerticalGroup 和 CenterContainer。
运行 python tests/run.py。临时文件使用 TMPDIR、TEMP 或 TMP 指定的目录。报告默认写入 test-results.json（忽略提交），也可以用 MOON_TEST_REPORT 指定输出路径。

默认也会查找插件仓库同级的 koreader-2026.07/frontend；缺失时仅使用月读控件测试桩，报告中 koreader_layout_source 为 null。

验证版本：Moon 1d78614d0114285420fbf02b9ba3dbcc13ec3846、033b6a3777f4d35a22e0a4d435b41960f2ef156b；KOReader 2026.07。

检查覆盖：底栏 7 种增强样式 × 3 主题 × 文字开关 × 紧凑开关；原生委托；侧栏 / 页内标签作用域；原生长按与图标；可选组件惰性注册；心情加分上限、挑战基线与单次奖励；统计查询范围和缓存；未来日期 / 跨午夜时段；整数图片缩放及缓存上限；事件与可见生命周期；100–180% 缩放；官方首页注册表实际创建组件。

设备、字体、数据库和图像解码使用边界桩；不替代 Kobo 实机验证。
