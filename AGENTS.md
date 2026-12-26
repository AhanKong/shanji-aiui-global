# 闪记 Shanji

面向 Rokid Glasses 的离线闪卡复习智能体。招牌叙事「说出来，才算记住」：先开口回忆再翻面核对；考前入口命名「考前冲刺」，弱卡按调度再回来（语音判题真机未验，文案不宣称已上线判题）。内置 45 张预设卡片（高数、四六级、计算机基础各 15 张），使用 FSRS-5 调度算法安排复习，支持考前模式集中刷卡、3 步撤回、指纹去重导入与 200 卡上限淘汰，并提供四位码同步界面。

## 页面结构

- **HOME**（pages/home/home）：首页，展示项目名、今日待复习数量与进度，提供「开始复习」「考前模式」「同步」三个入口；有复习历史时额外显示「连续N天·近7天N次·记住X%」统计行，无历史不显示、不造假0。
- **REVIEW**（pages/review/review）：复习页，卡片正反面翻转，自评三档（不会/模糊/会），FSRS-5 调度下一张。通过 `?mode=normal|exam` 区分普通复习与考前模式。
- **SYNC**（pages/sync/sync）：同步页，四位码输入/显示，网络同步失败有明确提示。

## 复习算法

- **FSRS-5**（core/fsrs.js）：19 权重参数化 FSRS-5 实现。R(t,S)=(1+FACTOR·t/S)^DECAY，DECAY=-0.5，FACTOR=19/81。三档映射：不会=again(1)、模糊=hard(2)、会=good(3)。首次评分特殊间隔：模糊+4h、不会+10min、会按间隔公式。不会（任何次）+10min 并在队列中插入到 queue[idx+3] 复现（idx 为被评卡下标，队列不足则放队尾，同一卡不重复插入）。间隔 I=S/FACTOR·(Rd^(1/DECAY)-1)，标准 Rd=0.90/max365 天，考前 Rd=0.95/max7 天。进度字段：stability/difficulty/reps/lapses/lastRating/lastReview/nextReview/interval/scheduledDays。
- **考前模式**：examMode 传入 gradeAndUpdate 参与 FSRS 调度（Rd=0.95/max7 天），不只筛队列。
- **3 步撤回**：每次 confirmRating 前保存快照（cardId/prevProgress/queue/currentIndex/reviewed/againCount），栈最多 3 步。Backspace（双击）在 review 中打开菜单（回首页不撤回/撤回上一张/继续复习），完成页与菜单返回不撤回，栈为空直接回首页；撤回恢复 FSRS 字段、queue/index/计数。存储一律 JSON 字符串落盘（模拟器对象存储重启可能丢失）。

## 卡片管理

- **200 卡上限淘汰**（config MAX_CARDS=200，scheduler getAllCards）：getAllCards 返回副本并标记 source:'builtin'|'custom'（内置+customCards-evictedIds），按指纹去重时 custom 与 builtin 重复则合并进度到保留卡 id（保留 lastReview 较新者）再丢弃重复卡。导入合并后超限时按优先级淘汰：先 good+nextReview 最远者、再 good 较近者、再未学 custom 卡、最后未学 builtin 卡——淘汰排序用 source 字段判定，不用 id 前缀正则。保护 again/hard 卡永不淘汰。淘汰同步删 progress、从 customCards 移除（custom）或存入 evictedIds（builtin+custom 防复活）、删其 contentOverrides。
- **指纹导入保进度**（scheduler importCards）：按内容指纹匹配（仅 front+back → trim → 折叠空白 → ASCII 小写 → 拼接，不计 trap），命中已有卡保留原 id 与全部进度字段，只更新内容字段（含 trap）；内置卡内容更新写入 contentOverrides 落盘（不修改 data/cards.js）；未命中才新增（id 冲突生成新唯一 id）；同批内指纹重复只保留一张。getAllCards 返回副本并标记 source:'builtin'|'custom'，按指纹去重时若 custom 与 builtin 重复，合并进度到保留卡 id（保留 lastReview 较新者）再丢弃重复卡。返回 {added, updated, skipped, evicted, total}，sync 成功文案显示统计。
- **VisualWidth 显示截断**（core/text.js）：visualWidth 对 CJK/全角/emoji 计 2、ASCII 计 1、组合标记/零宽计 0；truncateVisual 超宽截断以…结尾且总宽≤max。review 用 prepareCard 生成 frontText(≤52)/backText(≤24)/trapText(≤28) 供模板绑定，不改存储原文。答案面有 trap 时显示"易错：{trapText}"。

## 数据

- 45 张预设卡片离线内置（data/cards.js），不依赖网络加载。
- 卡片调度状态持久化到本地 storage（wx.*StorageSync），键名 `shanji_cards`；自定义卡 `shanji_custom_cards`；淘汰 id `shanji_evicted_ids`；内置卡内容覆盖 `shanji_content_overrides`（按保留卡 id 存 front/back/trap/tags/category/deckName）；复习历史 `shanji_history`（core/history.js，事件 {cardId,rating,at,exam}，上限 1000 条，坏数据丢弃，撤回同步删除最新事件）。
- 三档评分常量 RATINGS=['again','hard','good']，旧进度 lastRating='easy' 在 loadState 时自动迁移为 'good'。

## 权限

- 仅声明 `INTERNET` 权限（用于同步功能）。
- 不使用麦克风、相机、定位等其他设备能力。

## 限制

- 同步端点 SYNC_URL=https://shanji-relay.pages.dev/api/shanji/deck/（与 PitchHUD 同一 relay），fetch 拉取（wx.request 在模拟器无 statusCode 失败），404 映射码无效/过期，网络错误重试一次。
- 画布按 monochrome-green skill 规范使用 480×352px（用户指定 480×640，按 skill 约束调整）。
- 色值使用用户指定 #00FF66（rgba 等价 rgba(0,255,102,...)），与 skill 标准 #40ff5e 存在已知差异。
