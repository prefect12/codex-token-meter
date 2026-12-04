# Task Bar 0.1.23 (Build 24)

## 亮点更新

- **接入 Gemini / Antigravity 任务来源（只读）**：新增 `AntigravityActivityReader`，直接只读本地 `~/.gemini/antigravity{,-ide,-cli}/conversation_summaries.db` 与缓存 `transcript.jsonl`，实时展示正在运行、等待输入与最近完成的 Antigravity/Gemini 任务（含子任务、模型、Token 与 API 等价成本估算），点击卡片可直接唤起 `Antigravity.app`。
- **全面升级界面视觉与设计一致性**：参考 Raycast / Linear / Conductor 风格并与 AI Token Meter 深蓝灰面板视觉统一（`#12161E` 面板底色、`#1A202C` 圆角卡片、顶部渐变图标与可点击状态胶囊、分段筛选滑块、底部彩色状态/来源/项目/模型标签条与紧凑左栏分割线）。
- **Markdown 摘要清洗**：自动剥离任务标题与 2 行预览中的原始 `**粗体**`、`` `代码` ``、`#`、`>`、`---` 与 `[链接](url)` 语法符号，展示干净纯文本摘要。
- **修复头部胶囊裁切与弹窗大块空白**：
  - 修复顶部右侧状态胶囊数字与文字右边缘裁切问题（如 `Done 1` / `完成 1`），并支持点击胶囊直达对应筛选页。
  - 修复任务数量较少时弹窗底部保留历史拖拽高度（大块空黑区）的问题：已保存高度现在作为最大视口上限，少量任务时自动紧贴内容高度，切换标签页时平滑自适应。
- **同步中英文界面与更新 Hover 成本自测**：自动跟随 AI Token Meter 语言设置（`appLanguage`）切换中英文界面；更新 `--self-test-hover-cost` 覆盖现行 GPT-5.6 Luna 与 Gemini 4 Neon 费率。

## 验证摘要

- `./build_petbar.sh` 编译通过（`0.1.23 (24)`）
- 全部 4 项内置自测通过（`--self-test-plan-parser`、`--self-test-task-routing`、`--self-test-closed-pipe`、`--self-test-hover-cost`）
- 单元测试通过（`TaskBarProcessRunnerTests`、`ClaudeDesktopSessionsTests`）
- 实机 `--print` 验证成功识别活跃 Antigravity/Gemini 任务；多状态渲染截图（标准卡片、紧凑布局、单任务、空态、Hover、Plan、Tooltip、设置页）全部核验通过
