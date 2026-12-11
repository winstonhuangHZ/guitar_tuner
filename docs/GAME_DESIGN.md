# Guitar Toolkit — 游戏与听力训练设计规范

> 状态：产品及工程设计提案（不是已实现功能）。  
> 日期：2026-12-11  
> 审计基线：[926e91e](https://github.com/winstonhuangHZ/guitar_tuner/commit/926e91e8d2460248a0f7602a0195e12c06c99cc7)。  
> 关联：[PRODUCT_ROADMAP.md](PRODUCT_ROADMAP.md)。本文件细化其 Games、Ear Training、Practice Journal 章节；涉及游戏体验时，以本提案经维护者确认后的规格为准。  
> 目的：从“十五种随机选择题”升级为少量真正有不同玩法、可反复游玩且具有学习价值的活动。本文中的参数均为建议初值，应通过用户测试和音频验证调整。

## 1. 现状审计：为什么不好玩

当前实现已有 7 种 Games 和 8 种 Ear Training 活动，共享 LearningView、LearningQuestion、LearningQuestions.make 和 PracticeJournal。确定性随机数、指法正确性检查、暂停、跳过、成绩记录、音频所有权等基础应保留。不需要重写整个应用或废弃现有 DSP。

| 问题 | 源码依据（基线） | 用户影响 |
| --- | --- | --- |
| P0：有放回抽题 | LearningQuiz.swift:78–96，每题重新 shuffle 并 randomElement | 同一局连续重复目标，部分和弦一次也没练到 |
| P0：难度与范围含义不清 | LearningView.swift:128–142，Difficulty 与 Chord range 同时出现；后者选项为 Difficulty range / C, G, D and Em / Favorites | 用户不知道会遇到哪些题，也不知道两者如何相互作用 |
| P1：指法多样性不足 | LearningQuiz.swift:44–67，默认基于手写库，多数动态搜索只取 first，按音级集合去重 | 无法充分利用社区和弦指法、多把位与自定义调弦 |
| P1：难度逻辑不一致 | LearningQuiz.swift:116–170，部分题型没有根据 level 改变范围，Hear 与 Quality 共用分支 | Advanced 不一定更难，多个活动名义不同、体验相同 |
| P1：小题库不可玩 | LearningQuiz.swift:87–88 强制四个候选；78–82 播放类共用两目标限制 | 收藏少于四个和弦时选择题可能无法开始；单和弦弹奏也被无端限制 |
| P1：错题永久累积 | LearningView.swift:167–181，历史 review 直接拼接，按完整对象去重 | 选项顺序改变就可能产生“新错题”，已掌握题仍反复出现 |
| P1：节奏单调 | LearningView.swift:225–261，共用纵向选项与 Continue；memory 固定隐藏 3 秒 | 不同活动缺乏独立的核心交互 |
| P1：评估覆盖不足 | LearningChecks.swift:6–46，测试确定性、数量、题内选项与部分音频特征 | 没有整局目标覆盖、连续重复、跨局新颖性与复习退出测试 |

标准调弦 Beginner 有 8 个常用和弦目标。在假设均匀、有放回抽取的情况下，10 题的期望不同目标数为 8×(1−(7/8)^10)≈5.9，20 题约 7.4；10 题至少有一次相邻相同目标的概率为 1−(7/8)^9≈69.9%。这只是解释当前生成机制的理论模型，不是运行 App 得到的观测值；不同活动、调弦和范围不一定满足这一假设。

### 成功标准

- 普通用户进入游戏后，能够在两次操作内使用合理默认设置开始。
- 在开始前看懂“练什么、怎么玩、玩多久”，不必理解内部的 level、range 或算法阈值。
- 初次学习时优先覆盖新知识点；重复必须服务于复习、熟练度或刻意的切换训练。
- 每种主要玩法有可辨认的交互与反馈，而不只是换一道选择题。
- 游戏适用于没有吉他、没有麦克风权限的用户；需要弹奏的活动明确标识。
- 不强制账号、联网、广告、订阅、金币、生命值、连续打卡或排行榜。计时挑战可选。

## 2. 信息架构与首页

### 2.1 建议导航

保留 Practice 下的 Games、Ear Training、Progressions、Bend Trainer、Practice Journal。Games 与 Ear Training 共用会话、学习内容与统计模块，但不强行共用同一个题目页面。

Games 首页按实际玩法组织：

| 分组 | 活动 | 简短说明 |
| --- | --- | --- |
| Chords | Chord Time Attack / Chord Quiz / Build the Chord / Chord Memory | 识别指法、构建和弦与记忆 |
| Fretboard | Fretboard Hunt / Note Finder | 直接在指板找音 |
| Play your guitar | Play the Chord / Chord Switching | 使用真实吉他练习 |
| Ear Training | Pitch Challenge / Interval Trainer / Chord Quality / Scale Trainer / Relative Pitch / Progression Trainer / Rhythm Listening / Pitch Matching | 以听觉或声音反馈为核心 |
| Review | Smart Review | 复习到期或薄弱的技能 |

Chord Quiz 是原 Name the Chord 和 Find the Shape 的统一入口，可选择看图认名、看名称找指法或混合；Hear the Chord 与 Chord Quality 合并为一个入口（默认辨别质量，后续增加有参考音时的和弦根音/功能判断）。原有枚举和历史记录应兼容，不因重新命名丢失旧数据。

### 2.2 首页与活动卡片

不再默认展示一个包含十五个同质按钮和大量全局设置的表单。每张卡片包含图标、游戏名、一句话目标、预计玩法时长、是否需要吉他/声音，以及可选个人最佳成绩。主要活动提供 Quick Play，次级入口提供 Customise。

示意：

    GAMES                              Practice history
    Pick a challenge

    [ Chord Time Attack ]  [ Fretboard Hunt ]
      30 seconds             Find notes on a real fretboard
      Best: 18 correct       Standard E · Frets 0–5
      [Play]                 [Play]

    [ Build the Chord ]    [ Chord Switching ]
      Make a chord           Requires guitar + microphone

    Review  ·  4 skills to revisit

macOS：使用自定义卡片与响应式网格，宽窗口可分栏，窄窗口自动堆叠；保持现有侧栏。iOS：单列或两列紧凑布局；iPad 利用宽屏。不要为全部活动增加新的顶层 tab。

### 2.3 全局设计语言

黑白低饱和、精密乐器工具感。沿用 TunerTheme / ToolkitPage / ToolkitButtonStyle 的共享基础，但允许按游戏定制布局。系统默认蓝色 Picker 不是主要交互；使用自定义卡片、chip、可访问的 segmented control、明确的 primary action。语义色仅辅助反馈：正确、错误、当前目标、未确认；不能只用颜色表达状态。

每屏一个明确任务。问题/指板/播放控件是视觉中心，进度、分数、暂停退出退居辅助层级。避免每题闪现多条提示或持续展示很大的设置表单。

- 动画简短、可关闭；支持 Reduce Motion、VoiceOver、键盘控制与 Dynamic Type。
- 无声环境可玩视觉题；声音题必须先说明需要听声音并有重播按钮。
- 答题时不显示正确答案（包括辅助功能标签、音高图、频谱或播放标题），结束后再解释。
- 操作不依赖精确拖动、小点击目标或颜色辨认；触屏目标尽量 ≥44 pt。
- 学习模式无时间压力；竞速模式明确标识，可随时退出。

## 3. 重做难度和练习范围（P0）

### 3.1 删除含糊的 Chord range / Difficulty range

Difficulty 和 Range 不应作为两个抽象、互相覆盖的全局设置。难度实际上包括知识范围、把位、识别精度、时间压力、是否提示、听觉变量等多维因素；不能用同一 Beginner / Intermediate / Advanced 标签控制一切。

**建议普通模式只展示一个具体可理解的“练习内容 / What to practise”选项组**，每张卡片有标题和实际内容摘要。难度级别作为可选快捷预设，不是另一个必选层。

示意：Chord Quiz / Chord Time Attack 的开始页

    WHAT TO PRACTISE

    ● Open chords
      C, G, D, A, E, Am, Em, Dm · 8 chords
      Common open-position shapes

    ○ Barre chords
      F, Bm, B♭, F♯m… · movable shapes

    ○ Sevenths & suspended
      7, maj7, m7, sus2, sus4

    ○ All playable chords
      Includes alternate positions and extended qualities

    ○ My favourites
      [actual count] saved chords

    ○ Choose chords…
      Select roots, qualities and positions

    10 questions                     [Start]

上面的内容为示例；实际数量必须由过滤后的有效题库计算，而不能写死。若当前是非标准调弦，显示实际可用和弦/把位并注明调弦。若没有足够的合法候选，显示原因并提供变更范围、增加收藏、切换调弦或其他适合的游戏入口。

保留 Easy / Medium / Hard 或 Beginner / Intermediate / Advanced 只作为快捷按钮时，必须同时显示它们会改变什么，例如“Open chords · frets 0–4”，不能只显示三个模糊标签。选择自定义后展示 Custom，而不是另一个难度覆盖它。

### 3.2 每个游戏自己的设置

| 活动 | 主要内容选择 | 可选挑战参数 |
| --- | --- | --- |
| Chord Quiz / Time Attack | 开放和弦、横按、扩展和弦、收藏、自定义 | 单把位/多把位、图认名/名找图、题数或时长 |
| Fretboard Hunt | 品位 0–5、0–12、全指板、指定弦组 | 自然音/全部半音、单目标/全部位置、计时 |
| Pitch Challenge | 自适应（默认）或固定音分差 | 50/35/20/10/5¢、音色、听力题组长度 |
| Interval Trainer | 常见音程、完整简单音程、复音程、自选 | 上行/下行/同时/混合，音域 |
| Chord Quality | 大/小三，增/减/挂留，七和弦，扩展和弦 | 根音位置/转位、音色 |
| Scale Trainer | 大小调/五声音阶、常用调式、完整支持库 | 上行/下行、速度、音域 |
| Chord Switching | 选 2–4 个实际要练的和弦（默认可推荐） | 自由切换/节拍同步、BPM、轮数 |
| Play the Chord | 自选和弦或学习包 | 是否显示指法、确认时间、题数 |
| Rhythm Listening | 基础拍号、节奏型、奇数拍/切分 | 节奏速度、模式、回放次数 |
| Pitch Matching | 可演奏音域、指定弦或音区 | 容差、是否显示音名、参考音重播 |

默认推荐内容应由当前乐器、调弦和可用题库决定。听力训练通常与调弦无关；Pitch Matching 等需要实体乐器的模式要校验实际可达音域。

### 3.3 自定义内容选择器

为和弦题提供搜索、多选根音/质量、实际可用指法数、收藏导入；支持一键全选/清除、预览选中目标。按内容选择，不要求用户输入 MIDI 或质量枚举。可以复用现有和弦选择器及搜索 UI，但不能再次使用超长原生下拉菜单。

自定义内容与游戏设置分离保存。每个模式保存上一次有效选择；旧设置加载时迁移或回退默认。开始前只显示简洁摘要：例如 “8 chords · Open positions · 10 questions”，高级设置折叠。

### 3.4 题数、时长与小题库

- 普通练习默认 10 题，可选 5/10/20 或自由练习。普通练习不倒计时。
- Time Attack 默认 30 秒，可选 60/120 秒；时间是该模式的本质，不作为全局 difficulty。
- 内容池不足四个目标时，允许二选一或三选一。仅一个目标时可使用构建、逐弦、记忆回忆或实体演奏练习；不要生成答案已经显而易见的选择题。
- 题数超过可用内容时提前告知“会进入第二轮，并尽量改变把位/音区”；允许缩短题数而不是偷偷重复。
- 每项设置只在影响当前玩法时显示。明确区分目标池与用于生成干扰项的合法候选池；若选择四个和弦学习，可允许已配置的其他干扰项，但不能默认考察范围外的正确答案。

## 4. 题库、多样性与复习引擎（P0/P1）

### 4.1 区分知识点、题目实例、选项顺序

建议引入稳定的 SkillID、ItemID、AttemptID。当前 LearningQuestion 的 Equatable 比较包含选择顺序、音符序列等，不适合定义“同一知识点”。

| 身份 | 例子 | 用途 |
| --- | --- | --- |
| SkillID | chord:C:maj / interval:7 / pitch:sharp-flat | 学习掌握、复习统计 |
| ItemID | chord:C:maj:standard:open:frets-x-3-2-0-1-0 / interval:7:root60:descending | 同一具体题目去重 |
| AttemptID | 每次答题唯一 ID | 分数、用时、历史 |
| Presentation | 干扰项排列、界面显示顺序、重播状态 | 不改变题目身份 |

指法类 ItemID 应包括乐器、有效调弦、capo 语义和实际品位/弦位；同一组音的两个不同指法允许分别出题，若题目按音级集合判断则等价答案不能成为干扰项。音程类 ItemID 应包括距离、方向、根音与相关音色变体。答题前不能因错误的 pitch-class 折叠而混淆复音程和简单音程。

### 4.2 Shuffle Bag：默认均衡模式

对稳定排序后的有效目标生成洗牌袋（seeded RNG），无放回抽取。耗尽前不再抽同一个目标；耗尽后再洗牌，尽量保证上一轮尾部与下一轮首部不同。对具体指法/音区另建变体袋，避免同一知识点总是同样呈现。

伪代码：

    validate available skills and variants
    if session is switching: use explicitly selected pair/sequence
    else:
        for each question:
            if bag is empty: refill and shuffle
            avoid immediate repeat across refill when possible
            skill = next skill from bag
            variant = next valid variant for skill
            generate valid distractors, balance answer positions
            emit stable item ID + randomised presentation

要求：

- 第一轮至少覆盖所有有效目标一次，才允许目标重复；若一局短于题库，只抽不同目标。
- 若只有一个目标，不进行无限重抽或强行防重复；明确这是单目标练习。
- 不为追求选项位置均衡而泄露可预测模式。使用随机排列后在批次级控制极端不均衡。
- 对二元听力题，答案方向在整个题组大致均衡，但不严格交替，也不允许由前题推断后题；平衡随机根音、偏移与音色。
- Chord Switching 是例外：用户选择的 ABAB 或 ABCD 循环是刻意练习，不计为多样性缺陷。
- 同一复习技能再次出现时优先更换合法题目变体；若无变体则适当拉开距离，不伪造变体。
- 近几局记录最近题目（例如最多 30 个实例，按活动/调弦/内容范围隔离），新局优先未见变体。不同练习范围可使用共同 SkillID 但题目不能错误跨调弦。
- 保持确定性随机数，以 seed、配置与初始复习快照复现同一会话。不要依赖 Set/Dictionary 的未定义迭代顺序。

### 4.3 利用完整和弦库

当前只保留每个音级集合的一个指法，默认使用手写库。将“一个和弦知识点”与“多个候选形状”分层。

1. 从 ChordLibrary、CommunityChordLibrary、ChordVoicingSearch 取得相应调弦的合法候选。
2. 根据练习包过滤开放/横按/品位跨度等，限制不合理或难度不符的指法；按来源、指法可行性和难度排序。
3. 验证实际发声音级集合、根音/低音条件、弦数、capo 相对品位和可见图示一致。
4. 对同一和弦保留多个合法形状；题内干扰项必须语义不同，除非明确是多选题。
5. 遇到 C6/Am7、sus2/sus4、对称和弦、转位等命名歧义，要么限定低音/上下文，要么接受等价命名，不能把音乐理论上正确的答案判错。

缓存按调弦、capo、内容包、指法约束和题库版本建立索引；不要每一题重新运行大量指法搜索。后台生成可取消，过期结果不能覆盖新配置。

### 4.4 三种学习策略

- Explore / New material：优先未见技能和变体。
- Balanced（默认）：按洗牌袋覆盖选定范围。
- Smart Review：优先到期的薄弱技能，保留一定比例的新内容与正常复习。

不要求首版完整实现 FSRS/SM-2。建议用可解释的规则：第一次错题隔 3–5 个其他题目再练；本次正确后延至后续会话；多次独立正确后降低频率。无信号或不确定不算知识错误，跳过可单独记录；使用提示的正确不等同于独立掌握。早期可将新增内容/到期复习比例设为约 70/30，题库小或用户选择纯复习时调整；不强行牺牲整局覆盖。

### 4.5 掌握度与复习历史

保存每个 SkillID 的 attempts、unaidedCorrect、assistedCorrect、incorrect、skipped、lastSeen、lastCorrect、consecutiveCorrect、nextReviewAt。ItemID 保存最近见过的变体，Attempt 保存上下文和结果。

首版用“Not practised / Learning / Familiar / Ready to review”比未经校准的 0–100% mastery 更诚实。进阶可显示实际统计量与趋势。旧 PracticeJournal 的 review 列表只能迁移出有证据的历史错题，不能凭空生成以前没有记录的逐题正确记录。

## 5. 核心新游戏 A：Chord Time Attack（P1）

**体验目标：快速识别和弦，并在短时挑战中自然建立熟悉度。** 它不是普通 Chord Quiz 加一个计时标签，而是独立的竞速玩法。

### 5.1 游戏配置

- 时长：30 秒（默认）、60 秒、120 秒。
- 内容：开放和弦、横按、七和弦、自选、收藏等；默认使用上一局有效内容。
- 题型：看图认和弦（MVP）；后续看名称找形状、混合。
- 输入：鼠标/触屏点击，macOS 键盘 1–4 选择（实际选项不足四个时只启用有效键）。
- 不需要麦克风。普通 Chord Quiz 继续提供不限时学习模式。

### 5.2 页面

    CHORD TIME ATTACK       00:24       Pause
    ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    Score 120       Streak 4       Best 180

                 [large chord diagram]
                 What chord is this?

              [ Am ]        [ C ]
              [ Em ]        [ A ]

                       Skip

计时器使用单调时钟，显示剩余时间；页面中心是大指法图。选择按钮保持稳定位置、大小，避免选项切换时布局跳动。下一题不需要 Continue。

### 5.3 游戏循环

1. 预生成足够题目或按需补充队列；加载中不消耗挑战时间。
2. 开始前可有 3-2-1 倒数（可跳过或减少动画）。
3. 答对：短暂反馈（建议 150–250 ms），立即下一题；错误：显示正确答案（约 400–600 ms），连击归零，再下一题；跳过同样终止连击。
4. 反馈时间建议不消耗用户可操作时间，保持不同设备的一致性；或明确选择真实连续计时并固定反馈长度。MVP 采用可操作时间，页面注明。
5. 时间归零时关闭输入，结束当前会话；未作答当前题记为超时未完成，不自动记作音乐知识错误。
6. 暂停停止计时、隐藏题目与选项；继续后可短暂准备，但不能通过暂停重置当前题。离开页面安全结束或标为未完成。
7. 结束展示正确数、尝试数、准确率、最长连击、独立识别平均用时和需要复习的和弦。Practice again 开新题袋，不直接复用上一局全部题目。

### 5.4 计分

MVP 建议每答对 +10，错误 +0，连击每满 5 题给额外 +5；错误/跳过重置连击。不要因信号或设备原因扣分；该模式没有音频检测依赖。可调整数值但必须一致、清晰，并版本化评分规则。个人最佳按时长、内容包/题型、选项数和规则版本分别保存，不比较不同题库的成绩。另保留原始正确数与准确率。

### 5.5 验收

- [ ] 连续点击、长按或按键连发不能给同一题重复加分。
- [ ] 不出现上一题与下一题同目标，除非题库真的只有一个；第一轮覆盖有效目标后才重复。
- [ ] 倒计时暂停、恢复、切换窗口和时间到期边界准确；旧反馈任务不会推进新会话。
- [ ] 在选定范围内利用合法指法变体，干扰项不与答案等价。
- [ ] 不需要音频权限或联网；键盘和触屏可完成全局。
- [ ] 相同评分规则的个人最佳能跨启动保存，可删除。

## 6. 核心新游戏 B：Fretboard Hunt（P1）

**体验目标：训练吉他手直接定位指板上的音，而不是记忆某个文本答案。** 复用 FretboardView 的指板几何和 NoteMath，但新增可交互、隐藏答案的专用棋盘。

### 6.1 三种玩法

| 模式 | 任务 | 完成条件 |
| --- | --- | --- |
| Find a Note（MVP） | 找到任意一个指定音名，如 A | 点击一个正确位置 |
| Find All（MVP） | 找到可见指板上所有 A | 所有有效位置均被点击 |
| Name a Position | 高亮某弦某品，选择或输入音名 | 正确识别该位置 |

后续：Find the Interval（给定起点寻找指定音程）、Scale Hunt（选择全部目标音阶音）、Chord Tone Hunt（寻找当前和弦构成音）、指定弦/八度、无标记指板挑战。

### 6.2 UI

    FRETBOARD HUNT             Round 3 / 10
    Find every A
    Found 2 / 4                 [Hint]

    e  ─────┬─────┬─────┬─────┬─────┬─────
    B  ─────┼─────┼─────┼─────┼─────┼─────
    G  ─────┼─────┼─────┼─────┼─────┼─────
    D  ─────┼─────┼─────┼─────┼─────┼─────
    A  ─────┼─────┼─────┼─────┼─────┼─────
    E  ─────┴─────┴─────┴─────┴─────┴─────
       0    1     2     3     4     5

    Correct locations remain marked     [Skip]

上图仅为布局示意，2/4 不代表实际标准调弦 0–5 的 A 位置数量。真实界面必须根据可见范围计算分母。

点击正确位置保持标记，可选播放对应音；重复点击已找到位置不加分也不扣分。点击错误位置给短暂非颜色独占反馈，不永久留下大量标记。Hint 可展示一个正确位置或高亮相关弦，记录 assisted；不会把提示点自动记为独立正确。完成后显示完整位置和音名，下一题可自动或由用户选择。

### 6.3 内容与难度

- 默认：当前调弦、0–5 品、自然音 C D E F G A B、所有可用弦。
- 进阶：0–12 品、所有半音、指定弦组、指定八度。
- 自定义：可见品位范围、弦组、音名集合、显示弦名/品位标记、计时或不限时。
- 调弦与 capo 清楚显示；0 品代表当前有效空弦，capo 后的品位是相对位置。左手模式镜像视觉位置而不改变物理弦 ID。
- 非标准调弦、Nashville、鸵鸟调弦、贝斯、尤克里里等必须根据各弦实际 MIDI 计算；不能硬编码标准吉他指板。Chromatic 没有物理弦时禁用，并提示选择具体乐器。
- 小屏允许横向滚动或分页；Find All 的“全部”必须限定明确的活动范围，而不是滚动导致分母改变。可随时显示范围摘要。

### 6.4 题目与数学模型

每个位置由稳定 (stringID, fret) 唯一确定。soundingMIDI = openMIDI + capo + relativeFret。音名题用 MIDI mod 12，指定八度题比较完整 MIDI。先生成全部合法位置，目标必须至少出现一次。等音名按调性或用户偏好显示并接受同音答案。

例如标准调弦、无 capo、0–5 品的 A 位置是：第 6 弦 5 品、第 5 弦空弦、第 3 弦 2 品、第 1 弦 5 品；实际测试应根据算法自动验证。

### 6.5 统计和验收

显示找到位置数、误点数、提示次数、完成时间及容易混淆的弦组。默认学习模式不扣分或倒计时；可选 30 秒挑战，按独立找到的正确位置计分，不鼓励盲点所有品位。错误点击必须有限制（例如每次错误延时或准确率并列排序）并在规则中明确。

- [ ] 上述标准 E 的 A 位置测试正确，capo 与自定义调弦有独立回归用例。
- [ ] 不能重复点同一位置刷分；Find All 完成条件基于位置集合而非音名数量。
- [ ] 不出无解目标；新目标覆盖音名及弦组，避免同一位置连续重复。
- [ ] 触屏、鼠标、键盘、VoiceOver 均能操作，不靠颜色给出唯一反馈。
- [ ] 指板未揭晓时不显示答案音名或通过 accessibility label 泄露答案。

## 7. 核心新游戏 C：Pitch Challenge（P1）

**体验目标：训练耳朵分辨细微音高变化，特别适合想要不依赖调音器耳调的用户。** 这是现有 Sharp or Flat 的独立交互升级，不需要麦克风，不是让用户根据显示数字猜答案。

### 7.1 一题怎么进行

播放音 A（参考）与音 B（相对于 A 有正或负音分偏差）。用户判断 B 比 A 高还是低。两音由现有 ToneSynthesizer/播放系统生成，具有相同受控音色、响度、持续时间和包络，不能用音量/不同长度泄露答案。

    PITCH CHALLENGE                Trial 4 / 20

                       [ ▶ A → B ]
                       Replay pair

             Which note is higher or lower?

              [ B is lower ]   [ B is higher ]

                Current challenge: 20¢
                [Pause]                 [Skip]

“Current challenge”可展示偏差绝对值，或者由用户关闭；绝不能在答题前展示正负方向、实际频率、音名差异、答案相关频谱/波形。音符标签仅 A/B，不需要绝对音感。答后才显示 A、B 真实频率或方向、实际音分差和解释。

### 7.2 两个模式

**Adaptive（默认）**

- 初始偏移建议 50¢，阶梯 50 → 35 → 20 → 10 → 5¢；熟练后可以增加 3/2¢ 实验档（不作为默认）。
- MVP 使用“两次连续独立正确 → 更难一档；一次错误 → 更容易一档”的 2-down/1-up 式规则。正确后是否降级只依赖预定义规则，不因连续正确偷偷改变音色和响度。
- 已处于边界时保持，不超出档位；每次变化清除连续正确计数。跳过不算听力错误，不改变阶梯；可另记提示/重播。
- 每局建议 20 次已提交或跳过的试次，用户也可主动结束。记录每次偏移、方向、结果、用时及阶梯反转；按分档样本统计正确率。
- 结果称为“本轮练习表现 / 最稳定练习档位”，不声称是临床测得的听觉阈值。少量试次不足以建立精确心理物理阈值；后续如做正式阈值测试需独立协议、更多反转及统计方法。

**Fixed offset**

用户直接选择 ±50、35、20、10 或 5¢，用于练习同一难度。题组方向大致均衡但不强制交替；音区与根音变化，支持同一对声音重播。若设置单一根音，也需改变方向并保留合理的不重复策略。

### 7.3 播放与生成

- fB = fA × 2^(signedCents/1200)。以分数 MIDI 或频率生成，不把 B 四舍五入到整数 MIDI。
- 根音默认在舒适中音区随机（如 MIDI 48–66），避免极低频小扬声器表现不足；可选扩大音域。
- 先使用同一合成音色和响度，后续加入随机但一题内一致的音色（正弦、拨弦、较明亮音色）。同题 A/B 音色不能不同。音量调节对两音一致。
- 建议 A、B 各约 500 ms，中间间隔约 250 ms；每次重播使用原题音频，不重新随机 B。允许分别重听 A/B（作为可选训练辅助）。
- 用户选择 Replay、暂停、下一题、离开时，正确取消旧播放，避免重叠声音。不要偷偷开启麦克风；如果其他界面正在监听，协调播放串扰和既有会话。
- 先验证合成音频实测频率、包络、避免削波与音高泄露。实际听感受音量、耳机/扬声器和环境影响，不能根据一次表现推断听力健康。

### 7.4 结果页

    Pitch Challenge complete
    16 / 20 correct
    Most practised offset: 20¢
    50¢   4 / 4
    35¢   3 / 4
    20¢   5 / 6
    10¢   4 / 6
    [Play again]  [Practise 10¢]  [Review]

示意数据，不是阈值测量。显示分档分母；样本很少时注明，不只展示一个最高难度。最佳成绩按模式、音区、音色、规则版本区分；不把容易档位的正确率与困难档位直接横向排名。

### 7.5 验收

- [ ] 偏移频率计算精确，正负方向与正确选项一致，音分不是半音。
- [ ] 两次连续正确、一次错误、边界、跳过、暂停、恢复的阶梯状态机均有确定性测试。
- [ ] 重播保持题目不变，不提前揭晓答案；听音期间不会开启麦克风。
- [ ] 固定模式多 seed 下方向分布合理，避免极端连续偏向和机械交替。
- [ ] 实机验证输出、音量、取消、重播和音频中断；自适应结果不宣称临床意义。

## 8. 其他已有活动的玩法升级

### 8.1 Chord Quiz / Memory / Build the Chord

Chord Quiz：保留不限时看图认名和看名称找图。选项改为 2–4 张合适大小的卡片，答后可展开音级、指法和同一和弦其他把位；允许立即下一题或阅读解释。提供可配置混合题型。

Chord Memory：当前固定三秒展示后只要求答出名称，容易变成普通看图题。建议加入真正记忆任务：显示目标形状 → 用户主动 Ready（可选自动隐藏）→ 在空白指板构建该形状或选出正确形状。提示后标记 assisted。可根据目标难度调整展示时间；不需要把所有人限制在三秒内。

Build the Chord（P2）：给定名称，例如 A7，让用户从 12 个音级中多选 A、C♯、E、G；或在可点击指板上构建合法指法。构成音模式验证完整目标集合，实用指法模式可以允许明确列出的省略音/转位规则。不能要求唯一手写指法。错误后解释缺失/多余音级，直接链接和弦库。

### 8.2 Play the Chord / Chord Switching

- Play the Chord 可以练一个和弦；不强制 switchingPair.count == 2。用户选择是否显示指法、参考音、逐弦验证。
- 新目标显示实际发声音或形状名，capo 存在时同时明确两者。当前生成与评分存在不同移调语义，应通过 UI 和模型统一定义，不让用户误判目标。
- Chord Switching 允许用户选择实际想练的两个或多个和弦。默认初学推荐 C↔G、Am↔Em、D↔G 等，后续可选择 F↔Bm、四和弦循环。
- Free switching：显示当前和弦和下一个，确认成功自动前进；统计确认用时（提示到算法判定，不是真正手指移动时间）。
- Tempo challenge（后续）：跟随节拍切换，每小节/指定拍数；需要 onset 与设备延迟验证，不能用 UI 时间代替音频时间。
- 进入下一题要求新拨弦或新的有效证据；不能因为上题残留声音、参考音或和弦音级重叠自动通过下一题。保留证据持续窗、静音/不确定分类和可选手动确认。
- 未检测到音高、信号不足和明确弹错分别显示。不因麦克风权限、噪声或算法低置信而惩罚用户。播放示范期间暂停或隔离评分。

### 8.3 听力其他活动

Interval Trainer：从常用音程到完整简单音程（含小二度、三全音、大小六七度），再到复音程；使用统一的音程表、上/下/同时/混合。答案解释半音数和听到的两个音；同音异名或增四/减五的歧义用共同名称或提供调性上下文。避免将旋律方向与音程大小混为一谈。

Chord Quality（合并 Hear the Chord）：从 major/minor 开始，添加 dim/aug、sus、七和弦等；随机根音，进阶改变转位/配器，但需保证仅凭声音能辨别正确选项。sus2/sus4 或其他等价集合在无根音上下文时不能成为互相排斥的答案。音色变化不得暗示质量。

Scale Trainer：复用 GuitarScale 的 17 类音阶定义（需要按音乐语义筛选，不是直接把全部塞进题库）。初学区分大调/自然小调/大小五声音阶；进阶加入布鲁斯、和声小调、调式；高级增加全音/减音阶等。明确升序/降序模式与 melodic minor 定义。完整播放与局部片段分开；片段不能唯一识别时接受多个答案或重新生成。

Relative Pitch：先播放主音，再判断音级；逐步从 1/3/5 到完整七音、变化音、短旋律。与 Interval Trainer 的区别是相对于调性中心而非任意两个音；需要时播放主和弦确立上下文。

Progression Trainer：复用 ProgressionTemplate，覆盖现有不同进行与大小调，统一罗马数字、拍数和实际和弦质量。先两三个容易区分的模板，后续加入转位/配器；不同选项如果音级与节奏实际完全相同，不可构成唯一选择题。

Rhythm Listening：当前仅使用高低音提示 2–4 拍分组；入门可保留拍组辨别，后续扩展真实重音、八分音符、休止、切分、三连音、5/8、7/8 分组。加“听后点击复现”作为独立交互；点击输入可先验证时序，麦克风节奏评分等待 onset / 延迟校准。避免把节拍数和拍号当成完全等价概念。

Pitch Matching：使用参考音后真实琴声跟唱/弹奏，明确当前目标音域与乐器可达范围；提供回放、容差设置、等待静音和独立确认。现有播放和捕获所有权隔离继续保留，测试其他窗口、耳机与扬声器同时使用的情况。

## 9. 统一会话与结果，但不统一全部 UI

建议让 LearningView 从通用大视图逐步拆成：

    GuitarTunerKit/Practice/Learning/
        LearningContent / LearningConfig
        SkillID / ItemID / Attempt
        QuestionBank / ShuffleBag / ReviewScheduler
        QuizSession / TimeAttackSession
        FretboardHuntSession / PitchChallengeSession
        LearningScoring / LearningStatistics
    GuitarTunerUI/Learning/
        GameHubView / GameSetupView
        ChordQuizView / ChordTimeAttackView
        FretboardHuntView / PitchChallengeView
        ChordSwitchingView / EarTrainingView
        GameResultView / ReviewView
        Components/

名称与路径是建议，不要求一次性搬移全部现有代码。优先添加可测试的纯逻辑层，把问题生成、正确性判断、时间、评分与状态迁移移出 SwiftUI。UI 只处理呈现、输入、播放、导航及必要的音频所有权。

通用状态：setup → loading → ready → active ↔ paused → feedback → finished / cancelled。答题提交只接受当前有效 AttemptID，保证幂等；延迟反馈与播放任务携带会话标识并可取消。自动前进、手动前进、倒计时到期使用同一状态机协调，不得重复记分。

PracticeJournal 继续保留已有历史/JSON/CSV；新增版本化存储逐题结果与复习进度。按活动与规则版本保存可比较成绩，明确旧版数据能支持什么。时间与分数在本地保存；不保存原始音频，不引入服务端。提供清除成绩/复习数据和记录开关，退出未完成局是否保存由用户可理解的规则决定。

## 10. 测试、指标和验收（P0）

### 10.1 多样性回归

新增测试不能只验证题数和选项有效：

- 标准调弦八个有效目标，count=8：八个不同目标；count=20：前 8 题覆盖全部、前 16 题每目标两次，第 17–20 题四个不同目标；轮次边界不相邻重复。
- count 小于池容量时无重复；池容量为 0/1/2/3 时返回明确可用模式或错误，有限时间结束，不死循环。
- 多个合法把位能在后续轮次出现，且同题的干扰项不会等价。
- 在多个固定 seed、不同调弦、capo、收藏范围和练习包下进行属性检查；随机分布测试采用宽容阈值和固定种子，避免脆弱的概率断言。
- Shuffle Bag、Adaptive Review、Chord Switching 三者分别验证；ABAB 不被错误当作重复缺陷。
- 二元题方向平衡，音程/音阶/进行覆盖符合配置；同一 seed + 相同配置/复习初始快照可复现。
- 不可用形状、同音异名、等价和弦、无解指板目标、不支持的复音程均有测试。
- 生成缓存、取消、快速切换设置、旧会话结果不得污染新会话。

建议报告指标：distinct skill count、distinct item count、adjacent repeat count、unseen coverage、review delay、题库规模、生成耗时、题目无效数。对于默认 Balanced 模式，池未耗尽时目标重复数为 0；对于 Adaptive 和刻意切换，按其明确规则验收。

### 10.2 交互和状态机回归

用注入时钟测试竞速/暂停/反馈，注入 RNG 测试序列，使用假音频输入测试等待与取消。实机验证 macOS 和 iOS 触控、键盘、VoiceOver、窗口关闭/后台、音频权限变化、播放中断、设备切换。不能用离线检查通过代替真实设备测试。

- [ ] 选择正确/错误/跳过只记一次；快速连击或上一次任务不会重复加分。
- [ ] 学习模式可不限时、查看解释；竞速模式不会被系统动画/加载无意消耗时间。
- [ ] 设置切换后展示与实际题库一致，旧记录可加载。
- [ ] 视觉游戏无麦克风权限也能完全运行；播放类不隐式采集。
- [ ] 反馈、提示、正确答案和不确定状态语义清楚；不会把算法失败写入错题。
- [ ] 练习进度、个人最佳与复习状态可清除；切换乐器不会错误使用其他调弦题目。
- [ ] 不联网仍可开始、结束并保存练习。

### 10.3 产品验收（真实用户）

请不同水平的用户在无额外说明时尝试：

1. 从首页开始一局开放和弦挑战。
2. 找到并改变“练哪些和弦”，解释他们预期会遇到什么。
3. 在 Fretboard Hunt 选择 0–5 品并完成一个目标。
4. 在 Pitch Challenge 听、重播、作答、理解结果。
5. 找到上一局错题或开始新内容，确认没有无意义连续重复。

记录是否需要解释设置、开始所需操作、困惑点、重复反馈、退出原因。建议的 2 次操作与上述参数是可用性目标，不是已达成指标。

## 11. 实施顺序：避免一次性大改

| PR | 优先级 | 范围 | 完成条件 |
| --- | --- | --- | --- |
| 1 | P0 | 题目身份、无放回抽样、小题库、整局多样性测试 | 现有活动变得不机械重复，保留旧 UI 也可验证 |
| 2 | P0 | 重做设置与游戏首页，内容包与自定义选择 | 不再出现 Chord range / Difficulty range 的含糊组合，开始前能预览内容与真实数量 |
| 3 | P1 | Chord Time Attack，独立会话、计时与本地最佳 | 30/60 秒完整游玩；自动推进、连击、键盘和状态机测试 |
| 4 | P1 | Fretboard Hunt，直接点指板 | Find a Note / Find All，支持当前调弦、capo、左手模式 |
| 5 | P1 | Pitch Challenge，固定与自适应 | 音频重播、阶梯逻辑、分档结果、无麦克风 |
| 6 | P1 | 社区指法变体、统一复习与掌握模型 | 真实覆盖多把位；错题随独立正确和时间变化，不永久堆积 |
| 7 | P2 | Build the Chord、Memory、Chord Switching 细化 | 各玩法有独特交互，现场弹奏需真实数据验证 |
| 8 | P2 | Interval/Scale/Progression/Rhythm 的内容与 UI 深化 | 难度真正改变题目；节奏检测依赖明确 |

PR 1–2 应首先解决当前用户已经遇到的问题；PR 3–5 是重点新玩法，可在共同基础完成后并行设计，不需要等待和弦 NNLS 优化。使用真实吉他的游戏继续以算法验证为前置，不为增加玩法而降低检测阈值。

每个 PR 写清范围、复用点、自动检查、实机验证结果或限制；不要新增未被实现的游戏入口。先做好三个核心游戏，再增加更多玩法。

## 12. 相关源码与非目标

- [LearningQuiz.swift](../Sources/GuitarTunerKit/Practice/LearningQuiz.swift)：当前生成器与模式定义。
- [LearningView.swift](../Sources/GuitarTunerUI/LearningView.swift)：当前设置、答题、音频、反馈。
- [PracticeJournal.swift](../Sources/GuitarTunerKit/Practice/PracticeJournal.swift)：记录与迁移。
- [LearningChecks.swift](../Sources/GuitarTunerChecks/LearningChecks.swift)：已有测试与扩展入口。
- [ChordLibrary.swift](../Sources/GuitarTunerKit/Chords/ChordLibrary.swift)、[ChordVoicingSearch.swift](../Sources/GuitarTunerKit/Chords/ChordVoicingSearch.swift)、[CommunityChordLibrary.swift](../Sources/GuitarTunerKit/Chords/CommunityChordLibrary.swift)：合法指法来源。
- [FretboardView.swift](../Sources/GuitarTunerUI/FretboardView.swift)、[Scale.swift](../Sources/GuitarTunerKit/Scales/Scale.swift)：可复用指板和音阶。
- [TunerController.swift](../Sources/GuitarTunerKit/Audio/TunerController.swift)、[ToneSynthesizer.swift](../Sources/GuitarTunerKit/Audio/ToneSynthesizer.swift)：共享音频与合成。

非目标：复制 GuitarTuna 的商业曲库、在线排名、强制每日任务、AI 生成未经校验的题目、将“学习掌握度”包装成专业水平或临床指标。本文基于静态源码审查和产品设计建议，未重新运行 Swift 测试或在真实 App 中评测。实际参数、可玩性和音频体验须在实现时验证。
