# Guitar Toolkit 产品路线图与功能规格

> 状态：提案 / 可拆分为独立开发任务，不代表功能已经实现。  
> 更新：2026-12-11；源码审计基线 [72ff2e2](https://github.com/winstonhuangHZ/guitar_tuner/commit/72ff2e2335a278eb0ad98e29fdf7561fc58a57b7)，已复核后续 [2f43220](https://github.com/winstonhuangHZ/guitar_tuner/commit/2f43220480dc2b5021f26d4010885ffcbe79ff3b) 的 iOS 音频会话修复。  
> 优先级：P0 = 发布/正确性基础；P1 = 下一阶段高价值；P2 = 专业功能与深化；P3 = 长期探索。优先级不等于承诺发布日期。

## 1. 产品定位

**Guitar Toolkit — Tune. Learn. Practise. Play.**

目标是成为免费的、可离线使用的、隐私优先的原生吉他工具箱，覆盖 GuitarTuna 的传统调音和学习用途，并提供更深入的专业工具。不以复制商业歌曲库、订阅服务、品牌界面或付费教学内容为目标。

原则：

- 不需要账号、网络连接、广告、订阅或服务器端音频分析。
- 继续使用 Swift / SwiftUI 和现有共享 GuitarTunerKit；优先复用现有模型和音频引擎，不为新功能重写整套程序。
- 默认界面保持简洁的黑白低饱和度风格，保留清晰的状态区别；可选系统/浅色/深色模式。
- 面向普通用户提供简单模式；频谱、噪声门、诊断信息等留给高级用户。
- 不把算法的不确定性当成演奏者错误。没有证据、信号不足、错误和正确必须分别表达。
- 所有练习题、合成示范及内置曲谱使用原创、公共领域或明确许可的材料。项目自身的开源授权须由维护者明确决定。

## 2. 现状与功能缺口

| 模块 | 已有基础 | 建议补充 |
| --- | --- | --- |
| 调音 | NSDF/MPM、自适应门限、自动/锁弦、自定义调弦、capo、参考音、调音历史、频谱 | 快捷调音、调弦收藏、逐弦完成状态、更多乐器、八度音准检查、频闪模式 |
| 和弦 | 46 个手写指法、559 条筛选社区指法、16 种质量、反向查找、指法搜索、扫弦和逐弦反馈 | 和弦游戏、切换速度训练、收藏、转位/斜杠和弦、难度过滤、全局左手模式 |
| 乐理 | 17 种音阶、指板、音级/音名、参考音、capo 支持 | 五度圈、CAGED、五声音阶把位、琶音、指板测验、合理的升降号拼写 |
| 节拍器 | 19 组拍号、奇数拍分组、细分、重音、Tap Tempo、采样级音频排程 | 自定义分组、预备拍、随机静音小节、渐进加速、节奏评分、菜单栏控制 |
| 练习 | 8 种和弦进行模板、24 个大小调、进行评分、推弦训练 | 自定义进行、听力训练、独立游戏、统一练习记录、音阶跟练、揉弦分析 |
| 曲谱 | 未见完整导入/跟练系统 | ChordPro、ASCII TAB、MIDI、循环与变速、原创练习包 |
| 平台 | macOS 14+ / iOS 17+ 代码；macOS 原生侧栏 | Menu Bar Tuner、紧凑窗口、iOS 真机验证、iPad、自适应导航、无障碍 |
| 发布 | 构建脚本、第三方许可、自检与公开 benchmark 报告 | 根 LICENSE、英文 README、Release、CI、安装说明、贡献指南 |

参考商业产品：[GuitarTuna 官网](https://guitartuna.com/)。对照仅用于确定产品需求，不主张该项目与商业产品性能等价。上述仓库状态来自审计基线，并非重新编译或设备实测。

## 3. P1：和弦学习游戏（Chord Games）

### 3.1 游戏入口与共用流程

在 Practice 中提供 Games / Ear Training / Progressions / Bend 等独立入口；macOS 在 Practice 侧栏直接展开，iOS 不将所有子功能塞进顶层 segmented control。保留原有和弦库与和弦体检。

首次进入可选择题型、难度、题量（例如 5/10/20）、是否计时以及目标和弦范围。默认 10 题、不限时，完成后显示正确率、常见错误、再次练习和错题复习。离线生成题目；不需要每日打卡或排行榜。

| ID | 游戏 | 交互 | 依赖与阶段 |
| --- | --- | --- | --- |
| G01 | Name the Chord | 显示指法图，四选一和弦名 | P1；无需麦克风 |
| G02 | Find the Shape | 给和弦名，从若干指法图选择正确者 | P1；无需麦克风 |
| G03 | Hear the Chord | 播放合成和弦，辨别质量或根音（有参考音时） | P1；复用合成器 |
| G04 | Play the Chord | 显示和弦名，可选查看指法；弹奏正确后前进 | P1；依赖可靠的目标和弦判定 |
| G05 | Chord Memory | 短暂展示指法后隐藏，再选择或弹奏 | P1；复用 G01/G04 |
| G06 | Chord Switching | 交替弹奏两个或多个和弦，统计成功次数和转换时间 | P1 实验，可靠起音检测后完善 |
| G07 | Fretboard Quiz | 给音名/弦品位置，找出目标音或选择音名 | P1；无需麦克风，后续加入弹奏模式 |

### 3.2 题库与难度

- Beginner：C、G、D、A、E、Am、Em、Dm 等常见开放和弦；先两三个和弦，再扩展。
- Intermediate：F、Bm、属七、挂留和弦、可移动把位。
- Advanced：maj7、m7、dim、aug、转位与多个合法指法；扩展质量以指法库实际能力为准。
- Custom：收藏和弦、当前调弦、错题池；生成不了合理指法时跳过该题，不产生无法回答的题目。
- 题目与干扰项应去重并按实际发声音级校验；同音异名、同音级集合的歧义不能被设计成只有一个正确答案。辨别和弦质量时随机根音和把位，避免用户背绝对频率或固定音色。
- 固定随机种子便于测试；游戏过程中可暂停、跳过、重听、退出。

### 3.3 麦克风游戏的判分

复用 ChordEvaluator 的目标音级反馈，而不是要求自由和弦分类器必须精确命名。和弦通过需要足够信号和持续证据；阈值、持续时间和宽限期应通过独立真实录音校准。识别不确定时允许继续弹奏，不自动扣分。若用户选择逐弦检查，明确提示麦克风无法证明是哪一根物理琴弦发出了某个音。

G06 第一版可记录从目标切换提示到新目标稳定通过的时间，称为“确认用时”，不要冒充真正的手指切换时间或毫秒级节奏精度；有时间戳可靠的 onset 检测后再改进。

### 3.4 建议实现与验收

复用 ChordLibrary、ChordVoicingSearch、ChordEvaluator、ChordDiagramView、ToneSynthesizer、PlaybackEngine。新增纯逻辑 GameQuestion / GameSession / QuestionGenerator / GameResult，UI 建议 ChordGamesView / GameSessionView / GameSummaryView。名称为建议，不要求机械照搬。

- [ ] G01/G02/G07 在麦克风权限被拒绝时仍能完整玩完。
- [ ] 题目只有一个合法选项或明确支持多个正确选项，题库与当前调弦一致。
- [ ] 暂停、跳过、重启时旧任务不会推进新会话。
- [ ] G04/G06 区分正确、明确错误、无信号和不确定；低置信度不自动惩罚。
- [ ] 游戏结束可重新练错题，统计结果可持久化。
- [ ] 纯逻辑检查覆盖题库生成、得分、随机种子、计时和边界条件；真实和弦游戏另做设备测试。

## 4. P1：听力训练（Ear Trainer）

第一批优先做不依赖麦克风的题型，避免被和弦识别精度阻塞。

| ID | 模式 | 规格 |
| --- | --- | --- |
| E01 | Sharp or Flat | 播放参考音和偏移音，选择偏高/偏低；从 ±50 音分逐步缩小到 ±5，偏移难度可配置 |
| E02 | Interval Recognition | 随机根音，辨别音程；上行、下行、和声音程可选，先纯四/五度与大小三度 |
| E03 | Chord Quality | 随机根音，辨别 major/minor；后续加入 dim/aug、sus、七和弦 |
| E04 | Scale Recognition | 播放完整音阶或片段，辨别大小调、五声音阶、布鲁斯和调式 |
| E05 | Relative Pitch | 给参考音/主音，辨别目标音级；不将绝对音感作为入门要求 |
| E06 | Progression Recognition | 辨认常见罗马数字进行；使用原创合成示范 |
| E07 | Pitch Matching | 用户听到参考音后在琴上弹奏，使用单音检测评估音高 |
| E08 | Rhythm Listening | 听节奏并选择拍型或点击模仿；后续与 Rhythm Trainer 联动 |

MVP：E01–E03，重听、难度选择、提交、正确答案解释、复习。播放前不显示答案音名；题目必须能重复播放，音量可调，不应因不同响度或固定音区泄露答案。随机音域、和弦转位及合成音色须在难度允许时变化。

E07 等需要录音的训练应区分参考音播放和答题阶段；播放结束后留出可配置衰减/静音窗口，避免 App 自己的声音被判为用户演奏。后续可增加耳机使用提示。

实现：在 GuitarTunerKit 增加 EarTraining 纯逻辑模块，复用 NoteMath 和 ToneSynthesizer；使用独立音频播放状态与现有共享引擎，不创建多套互相竞争的 AVAudioEngine。

- [ ] 每种题型生成的音程、音分、和弦构成正确，支持重复播放。
- [ ] 不授权麦克风仍可完成 E01–E06。
- [ ] 中途离开或切换题目会取消旧播放/任务。
- [ ] 不依赖固定音色猜题；音高题正确处理跨八度与参考音设置。
- [ ] 真机验证扬声器、耳机输出、静音状态和音频中断。

## 5. P1：macOS Menu Bar Tuner 与 Mini Tuner

### 5.1 使用场景

用户在浏览乐谱、DAW、网页或其他窗口时，无需打开整个 Guitar Toolkit 即可调琴。菜单栏是独立的快捷入口，但与主窗口共享调音设置、状态和音频引擎。

### 5.2 交互规格

菜单栏默认显示简洁调音叉图标；可选在主动监听时显示最近的有效音名与音分，例如 E2 +2¢。无信号或停止时显示静态图标而不是保留过期音高。默认关闭后台持续监听。

点击展开约 260–320 pt 宽的紧凑面板，包含：

- 当前乐器及调弦，下拉切换收藏/最近调弦。
- 大音名、音分、中央指针或线性刻度、明确的 Flat / In tune / Sharp / No signal。
- 各根弦的按钮：自动/锁定；可显示本次逐弦完成状态。
- Start / Stop Listening、参考音播放、Open Guitar Toolkit、Settings、Quit。
- 可选快捷节拍器入口：开始/停止、BPM 与 Tap Tempo；完整节拍器编辑仍在主窗口。

可选第二阶段 Mini Tuner：可置顶的紧凑窗口，适合谱架和录音环境；窗口位置/大小保存，支持键盘关闭。不要默认强制置顶。

### 5.3 生命周期与技术设计

在 GuitarTunerMacApp.swift 使用 SwiftUI MenuBarExtra（window 样式），共享现有 TunerController。先验证 MenuBarExtra 与普通 WindowGroup 共存，主窗口关闭后菜单栏仍可继续使用；修改目前 applicationShouldTerminateAfterLastWindowClosed 返回 true 的行为，并提供明确退出命令。

建立监听需求/所有权模型，例如主调音窗口、菜单栏、训练会话分别注册自己的 capture demand。只有活动需求存在时启动采集；关闭菜单或主窗口时，只释放该界面的需求，不能误停正在进行的练习。默认菜单关闭后释放其监听需求；若用户显式选择 Keep listening，显示明显录音状态和停止入口。区分 App 主动监听与输出播放所需的引擎生命周期。

菜单栏标题更新可节流至约 2–5 Hz（建议值，需实测）；面板内读数可保持现有刷新率。避免持续 FFT/chroma 计算、频谱绘制或每帧修改菜单栏导致不必要的电量与 CPU 消耗。深色菜单栏适配系统语义色。

- [ ] 只存在一个共享音频采集引擎，不重复请求麦克风或安装 tap。
- [ ] 主窗口与菜单栏调弦、capo、参考音高、锁弦和读数同步。
- [ ] 关闭所有主窗口后可从菜单栏重新打开；Quit 真正停止音频并退出。
- [ ] 默认不会在隐藏菜单、无活动练习时持续采集；权限被拒绝时显示恢复指引。
- [ ] 输入设备断连、睡眠唤醒、关闭面板、快速反复打开均不崩溃。
- [ ] VoiceOver 可读调音状态，颜色不是唯一反馈；Intel 与 Apple Silicon 实机或可用设备验证。
- [ ] 记录空闲、面板打开与持续监听三种情况下的 CPU/能耗和刷新表现，不先宣称节能。

## 6. P1：共同练习基础设施

### 6.1 Practice Journal / 间隔复习

新增版本化本地 PracticeStore，记录 session ID、日期、练习类型、有效时长、难度、目标、得分、漏题、不确定次数、确认用时等摘要。调音历史继续独立保存，不混入游戏成绩。

展示每日/每周时长、已练和弦、错题、进步趋势；默认支持本地清除和导出 JSON/CSV。无需账户或云端。统计应排除暂停时间，并清楚区分不同练习模式的分数。不把无信号当成学不会。

初版错题池采用简单加权抽题，之后再考虑 Leitner / SM-2 等间隔复习算法。用户可关闭记录，不持久化原始麦克风录音。

### 6.2 自定义和弦进行（Progression Builder）

复用 Progression / ProgressionStep / ProgressionTemplate；编辑和弦、每步拍数、拍号、BPM、循环、预备拍、调性和 capo。支持绝对和弦名与罗马数字两种表示，移调语义明确；自定义内容持久化，可复制文本或导入导出 JSON。

MVP：创建、编辑、删除、重排、循环、示范、现有判分；支持标准及当前调弦下可解析的合法指法。不能找到指法时展示原因，不能悄悄换成错误和弦。两音 power chord 的评分须按目标音级数处理，而非一律要求三个音级。

后续：程序化 bass/drum/backing track、blues shuffle / rock / swing、分轨音量和静音。使用原创合成素材；先通过回声与延迟测试，再把伴奏和实时判分同时开启。

### 6.3 通用产品体验

- 全局左手模式：镜像指法图、指板与弦位 UI，底层弦序/音高不变；所有页面共享设置。
- 搜索、收藏、最近调弦与和弦；多乐器配置文件（名称、调弦、弦长、弦规格、参考音）。
- 初次使用向导、逐弦完成提示、声音/触觉反馈开关、简单/高级显示。
- macOS 键盘快捷键；iOS 调音时按需保持屏幕唤醒；动态字体、VoiceOver、非颜色状态标识。
- 英语/简体中文优先；系统/浅色/深色主题，避免硬编码颜色导致黑暗模式不可读。
- 扩充 12 弦吉他、提琴家族、Cavaquinho 等乐器前验证音域和弦组；12 弦与曼陀铃的成对琴弦需要专门的数据模型，不能仅把它们当成普通独立弦。

## 7. P1/P2：专业调音与乐理工具

| ID | 功能 | MVP 和验收重点 |
| --- | --- | --- |
| T01 | Intonation Checker | 逐弦记录空弦与 12 品实际按弦稳定音；计算 1200 × log2(f12 / (2 × fopen))，报告偏差、重复性和置信度。仅对可调琴鞍给方向提示，提醒重新调音；不自动诊断或承诺修复木吉他琴桥 |
| T02 | String Tension | 同一弦相对张力 = 2^(半音变化/6)；绝对张力 T = μ(2Lf)^2，需要单位长度质量和弦长。整合自定义调弦，显示变化而不是宣称绝对安全上限 |
| T03 | Capo Calculator | 实际和弦、指法和调性双向换算；区分 sounding key 与 shape key |
| T04 | Strobe Tuner | 更细致的相位/频差可视化；模拟频闪界面不能宣称真实频闪硬件级精度，先校准和测量 |
| T05 | Vibrato Analyzer | 扩展现有 BendSession，估计揉弦速率、幅度、中心漂移、稳定性；排除失锁和泛音跳变，区分合成与真实验证 |
| T06 | Sustain / Pickup Analyzer | 固定测量条件下展示相对衰减时间与频谱比例；不把录音距离、增益和噪声的变化误解释为乐器性能 |
| M01 | Circle of Fifths | 选择大小调，展示调号、关系大小调、I/IV/V 和其他自然和弦，跳转指法/进行；验证等音拼写 |
| M02 | Scale Positions | 标准调弦的 pentatonic Box 1–5、CAGED、3NPS、琶音；任意调弦时仅显示有效推导的模式 |
| M03 | Chord Browser | 斜杠和弦、转位、扩展和弦、收藏、难度/横按/开放弦筛选、自定义指法；将指法库质量范围和实时识别候选独立管理 |
| M04 | Voice Leading | 推荐相邻和弦移动较少、跨度合理的把位；明确只是指法排序估计，不保证所有手型都舒适 |
| M05 | Key Finder | 从持续音级或和弦序列提出多个可能调性及依据；相对大小调有歧义时不强行给唯一答案 |

推荐先做 T01、T02、M01：现有数学和 UI 可以大量复用。T04、T05、T06 需要真实数据校准后才适合宣传。

## 8. P2：Rhythm Trainer 与节拍器扩展

节拍器已经提供采样时间排程、拍号分组和 hostTime。下一步增加：

- 自定义拍号/分组/重音、预备拍、定时练习、渐进加速、随机静音小节、Swing 与常见细分；清楚说明 BPM 的分母单位。
- 新增 OnsetDetector：宽频音频上的 spectral flux 或等效瞬态特征，自适应阈值、最小事件间隔、音频采样时间戳。不能以 UI 定时器的执行时刻充当实际拨弦时刻。
- 将目标事件与实测起音一对一匹配，在容差范围内报告早/晚、漏拍、多弹；显示偏差分布、平均绝对偏差和稳定性。
- 校准输入/输出延迟及时间基准；先提供点击/拍手练习，再加入单弦、扫弦、alternate picking、切分、三连音、奇数拍。
- 使用耳机或检测已知点击的串扰；不能因为节拍器声音从扬声器进入麦克风就判为演奏命中。
- 验收采用合成带已知起音时间的信号、真实录音、不同设备与速度；分别报告 precision、recall、时间误差和设备延迟。建议门槛应从实测基线确定，而非凭空指定精度。

## 9. P2/P3：本地 Songbook 与 TAB 跟练

不维护未经授权的流行歌曲库，也不依赖商业曲谱 API。允许用户导入本地文件；内置内容仅用原创、公版或明确授权的练习。用户文件不自动上传。

| 格式 | 阶段 | 范围 |
| --- | --- | --- |
| ChordPro | P2 | 歌词与和弦标记、移调、capo、滚动及段落 |
| ASCII TAB | P2 | 基础弦品解析、显示、用户补充节奏；普通 ASCII 不一定携带可靠时值 |
| MIDI | P2/P3 | 音符时间、伴奏、变速和循环；音高不必然决定物理弦位 |
| MusicXML | P3 | 乐谱及可用的吉他指法信息，按子集支持 |
| Guitar Pro | P3 | 评估格式/合法许可的解析库，明确支持的版本和技术标记 |
| PDF | P3 | 本地谱架、手动/自动滚动；不承诺自动识别音符 |

MVP 先用原创单音练习定义结构化 NoteEvent（起音、持续时间、音高、可选弦品、技巧），生成 TAB 显示。逐音等待模式复用单音检测；固定速度模式依赖 onset 和延迟校准；支持 A–B 循环、减速、预备拍、错误/不确定状态。复杂多音、滑音、推弦等后续加入。对音频无法区分的同音异弦不声称验证了指法。

## 10. P0：算法与真实设备验证

### 10.1 已知结果与下一步

参阅 [Guitar-TECHS 基线报告](../reports/guitar-techs/RESULTS-zh.md) 与 [12 月 10 日修复记录](../reports/guitar-techs/实施记录-2026-12-10.md)。报告中的 10,734 项检查通过是仓库自述的既有运行结果，本路线图未重新执行。

修复后符合筛选条件的和弦帧中，首选音级集合完全匹配率 P1 = 40.8%、P2 = 22.8%；不能把逐帧完全匹配率解读为实际练习成功率。数据仅来自少量电吉他演奏者及录音来源。新增 dim/aug 改善总体结果的同时，其他类型存在小幅回退。

- [ ] 共享采集、独立分析通路：调音窄频、和弦宽频、节奏瞬态；避免调音滤波器压制和弦需要的泛音。
- [ ] 对比现有 harmonic 方法与 NNLS 等多音估计，使用相同评分口径和留出数据；未合并的实验结果不作为生产指标。
- [ ] 记录事件级正确率、逐帧 precision/recall、拒识率、错误自信率、延迟、各和弦类型及录音来源表现；目标练习判分独立评估。
- [ ] 自建原声吉他数据集，覆盖不同弦、调弦、音量、拨弦位置、房间、手机麦克风和拾音器；标注实际事件、无信号和噪声。录音与标注获明确授权，记录采样条件；训练/调参/最终验证分组隔离，避免同一录音不同来源跨组泄漏。
- [ ] 检查噪声门、低音区响应、泛音误判、长窗延迟、参考音/节拍器串扰和掉帧。
- [ ] 保留独立的基准数据、脚本、配置和结果；不得以大量合成断言的数量代替真实性能。

### 10.2 音频生命周期

iOS 音频类别已在 2f43220 从 .record 改为 .playAndRecord，并处理内置听筒输出路由。**源码已修改，仍需真机验证**；不要重复提交相同修复。测试参考音、节拍器、监听同时开启，耳机、USB 接口、音频中断、休眠恢复、权限变化等。

在现有 AnalysisPipeline 中按活动功能启用必要的 pitch / spectrum / chroma / onset 计算，保持共享音频采集。现有 AudioSampleRingBuffer 使用 NSLock.try()，应描述为非阻塞写入而非严格 lock-free。测量真实音频回调、队列时序、缓冲丢帧、CPU、能耗和 UI 更新，再决定优化。

TunerController 已承担较多职责；随新增功能渐进拆分 AudioEngineCoordinator、分析需求、Playback、调音及练习会话。避免一次性重构。新持久化字段提供缺省值和迁移测试，旧设置不能因新字段缺失而整体丢失。

## 11. P0：发布与社区

- [ ] 根目录 LICENSE：维护者选择 MIT、Apache-2.0、GPL-3.0 或其他适合的授权；保留第三方许可与署名。不由路线图代替授权决定。
- [ ] 英文用户向 README（可另保留中文技术说明）、真实截图、平台与实际验证状态、下载与构建说明。
- [ ] macOS GitHub Releases 可下载 ZIP/DMG；明确 Intel/Apple Silicon 支持与签名/公证状态，不要求关闭系统安全保护。
- [ ] iOS 真机编译与测试；TestFlight/App Store 发布为后续独立决定。
- [ ] CI 运行 swift build、GuitarTunerChecks、评分脚本与回调检查；可用环境下增加 iOS 构建、UI 测试和 sanitizer。
- [ ] CHANGELOG、语义化版本、CONTRIBUTING、Issue templates、故障报告步骤与可选捐赠入口。
- [ ] 稳定发布后再考虑 Homebrew Cask。README 明确本地音频处理和历史保存策略。

## 12. 建议迭代顺序与任务拆分

以下为可独立合并的建议迭代，不是发布日期或版本承诺。非麦克风游戏和菜单栏可以与算法验证并行；不得让新 UI 阻塞核心修复。

| 迭代 | 任务 | 完成标准 |
| --- | --- | --- |
| Foundation | LICENSE 决策、iOS 真机验证、宽频/NNLS 对照、CI、首个可下载构建 | 明确支持边界，保留 benchmark 与回归结果 |
| Quick Tools | Menu Bar Tuner、Mini Tuner（后续）、Intonation Checker、调弦收藏、左手模式 | 快捷入口可靠、无隐式持续监听、旧功能不回归 |
| Learning MVP | G01/G02/G03/G07、E01/E02/E03、会话摘要、错题池 | 无麦克风权限也能学习，题库与评分可测试 |
| Learning Live | G04/G05/G06、E07、Practice Journal、自定义和弦进行 | 目标判分经真实录音验证，正确区分不确定与错误 |
| Theory & Practice | 五度圈、音阶把位、弦张力、和弦浏览器、节拍器扩展 | 与当前调弦/capo 正确联动 |
| Interactive | Onset、Rhythm Trainer、伴奏、音阶跟练、揉弦 | 独立设备延迟校准与声学串扰测试 |
| Songbook | ChordPro、ASCII TAB、结构化练习、MIDI、循环与变速 | 本地导入、许可清楚、按能力声明支持范围 |
| Long-term | 多音调音、更多乐器、音频转录、更丰富格式与可选学习包 | 独立验证后再公开宣传 |

### 下一批优先建议

1. Menu Bar Tuner（独立 macOS PR，共享音频生命周期）。
2. 游戏纯逻辑与 G01/G02/G07（不依赖麦克风）。
3. Ear Trainer E01–E03（复用参考音合成）。
4. Practice Journal / 错题复习（与前两类游戏联动）。
5. Intonation Checker 与弦张力工具。
6. 自定义和弦进行及真实麦克风游戏。
7. Onset / 节奏训练与本地 TAB。

每个功能 PR 应包含：明确范围、纯逻辑测试、必要的实机验证说明、设置迁移（如涉及）、README 更新（如已对用户开放）和未解决限制。避免把所有功能塞进一个大 PR。

## 13. 参考源码入口

- [GuitarTunerKit](../Sources/GuitarTunerKit/)：核心模型、音频与 DSP。
- [GuitarTunerUI](../Sources/GuitarTunerUI/)：共享 UI 与 macOS 侧栏。
- [GuitarTunerMacApp.swift](../Sources/GuitarTunerMac/GuitarTunerMacApp.swift)：MenuBarExtra、窗口生命周期入口。
- [AnalysisPipeline.swift](../Sources/GuitarTunerKit/Audio/AnalysisPipeline.swift)：分析任务与不同信号通路。
- [TunerController.swift](../Sources/GuitarTunerKit/Audio/TunerController.swift)：共享采集、状态与设备管理。
- [TunerController+Practice.swift](../Sources/GuitarTunerKit/Audio/TunerController+Practice.swift)：参考音、节拍器、进行、保存。
- [Progression.swift](../Sources/GuitarTunerKit/Practice/Progression.swift)：进行模板、会话与判分。
- [TunerSettings.swift](../Sources/GuitarTunerKit/Settings/TunerSettings.swift)：设置模型与迁移入口。
- [GuitarTunerChecks](../Sources/GuitarTunerChecks/) 与 [GuitarTunerBenchmark](../Sources/GuitarTunerBenchmark/)：测试与可复现评估。
- [第三方资料与许可证](../ThirdParty/README.md)。

本文件是产品与工程规划，不是功能已经完成的声明。实现时以最新代码、实机数据和维护者决策为准。
