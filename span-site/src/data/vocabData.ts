export type VisualTheme = 'darkPink' | 'auroraPinkGlass' | 'integratedReading';

export interface WordTokenGloss {
  token: string;
  lemma: string;
  pos: string;
  glossZh: string;
  glossEn: string;
  isTarget?: boolean;
}

export interface WordFamilyItem {
  form: string;
  pos: string;
  glossZh: string;
  glossEn: string;
}

export interface FsrsState {
  stability: number; // days
  difficulty: number; // 1 - 10
  reps: number;
  lapses: number;
  dueNow: boolean;
  lastRating?: 1 | 2 | 3 | 4;
}

export interface VocabItem {
  id: string;
  word: string;
  phonetic: string;
  pos: string;
  meaningZh: string;
  meaningEn: string;
  sentence: string;
  sentenceZh: string;
  sourceApp: 'Safari' | 'VS Code' | 'Preview' | 'Chrome' | 'Obsidian';
  sourceTitle: string;
  lexiconTags: string[];
  capturedTime: string;
  dayOffset: number; // 0 = today, 1 = yesterday
  deck: 'daily' | 'book';
  status: 'new' | 'learning' | 'review' | 'mastered';
  memoryNoteZh: string;
  memoryNoteEn: string;
  wordBreakdown: WordTokenGloss[];
  wordFamily: WordFamilyItem[];
  fsrs: FsrsState;
}

export interface CaptureCandidate {
  word: string;
  phonetic: string;
  pos: string;
  meaningZh: string;
  meaningEn: string;
  sentence: string;
  sentenceZh: string;
  sourceApp: 'Safari' | 'VS Code' | 'Preview' | 'Chrome' | 'Obsidian';
  sourceTitle: string;
  lexiconTags: string[];
  memoryNoteZh: string;
  memoryNoteEn: string;
}

export interface ReadingSample {
  id: string;
  app: 'Safari' | 'Preview' | 'VS Code';
  tabLabelZh: string;
  tabLabelEn: string;
  windowTitle: string;
  paragraphs: string[];
  candidates: Record<string, CaptureCandidate>;
}

export interface LexiconItem {
  id: string;
  code: string;
  nameZh: string;
  nameEn: string;
  category: 'exam' | 'frequency' | 'domain' | 'custom';
  wordCount: number;
  installed: boolean;
  enabled: boolean;
  sampleWords: string[];
  descriptionZh: string;
  descriptionEn: string;
}

export interface TrendPoint {
  label: string;
  minutes: number;
  words: number;
  reviews: number;
}

export interface HeatmapCell {
  date: string; // YYYY-MM-DD
  monthIndex: number; // 0-5 (Jun - Nov)
  dayOfWeek: number; // 0-6
  weekIndex: number;
  level: 0 | 1 | 2 | 3 | 4;
  newWords: number;
  reviews: number;
  minutes: number;
}

export const INITIAL_VOCAB: VocabItem[] = [
  {
    id: 'v-ephemeral',
    word: 'ephemeral',
    phonetic: '/ɪˈfem.ər.əl/',
    pos: 'adj.',
    meaningZh: '短暂的，转瞬即逝的；朝生暮死的',
    meaningEn: 'lasting for a very short time; transitory',
    sentence: 'The beauty of cherry blossoms is notoriously ephemeral in early spring.',
    sentenceZh: '早春樱花的绚烂向来转瞬即逝。',
    sourceApp: 'Safari',
    sourceTitle: 'The Atlantic — Notes on Attention',
    lexiconTags: ['IELTS', 'GRE'],
    capturedTime: '14:20',
    dayOffset: 0,
    deck: 'daily',
    status: 'review',
    memoryNoteZh: '词根 epi（在…之上）+ hemera（一天）→ 仅维持一天的 → 短暂的。',
    memoryNoteEn: 'From Greek epi- (upon) + hemera (day) — lasting only a day.',
    wordBreakdown: [
      { token: 'notoriously', lemma: 'notorious', pos: 'adv.', glossZh: '众所周知地；声名狼藉地', glossEn: 'famously or well known' },
      { token: 'ephemeral', lemma: 'ephemeral', pos: 'adj.', glossZh: '短暂的，转瞬即逝的', glossEn: 'lasting a very short time', isTarget: true },
      { token: 'blossoms', lemma: 'blossom', pos: 'n.', glossZh: '花朵；花簇', glossEn: 'flowers on a tree or bush' },
    ],
    wordFamily: [
      { form: 'ephemera', pos: 'n.', glossZh: '短命事物；印刷 ephemera 收藏品', glossEn: 'items of short-lived usefulness' },
      { form: 'ephemerality', pos: 'n.', glossZh: '短暂性；无常', glossEn: 'the quality of being short-lived' },
      { form: 'ephemerally', pos: 'adv.', glossZh: '短暂地', glossEn: 'for a very short time' },
    ],
    fsrs: { stability: 12.4, difficulty: 4.8, reps: 4, lapses: 0, dueNow: true },
  },
  {
    id: 'v-pragmatic',
    word: 'pragmatic',
    phonetic: '/præɡˈmæt.ɪk/',
    pos: 'adj.',
    meaningZh: '务实的，讲究实际的；实用主义的',
    meaningEn: 'dealing with things sensibly and realistically',
    sentence: 'The team took a pragmatic approach to balancing latency and memory usage.',
    sentenceZh: '团队采取了务实的方案来权衡延迟与内存占用。',
    sourceApp: 'VS Code',
    sourceTitle: 'SQLiteEngine.swift — Architecture Note',
    lexiconTags: ['CET-6', 'IELTS', 'Computing'],
    capturedTime: '13:45',
    dayOffset: 0,
    deck: 'daily',
    status: 'review',
    memoryNoteZh: '词根 pragm（行动、实践）+ -atic → 立足实际效果而非空谈理论。',
    memoryNoteEn: 'Root pragma (deed, act) + -atic — focused on practical results.',
    wordBreakdown: [
      { token: 'pragmatic', lemma: 'pragmatic', pos: 'adj.', glossZh: '务实的；实用主义的', glossEn: 'sensible and realistic', isTarget: true },
      { token: 'approach', lemma: 'approach', pos: 'n.', glossZh: '方法；路径', glossEn: 'a way of dealing with something' },
      { token: 'latency', lemma: 'latency', pos: 'n.', glossZh: '延迟；潜伏期', glossEn: 'delay before data transfer begins' },
    ],
    wordFamily: [
      { form: 'pragmatism', pos: 'n.', glossZh: '实用主义；务实态度', glossEn: 'a pragmatic attitude or policy' },
      { form: 'pragmatist', pos: 'n.', glossZh: '实用主义者', glossEn: 'a person guided by practical considerations' },
      { form: 'pragmatically', pos: 'adv.', glossZh: '务实地', glossEn: 'in a sensible and realistic way' },
    ],
    fsrs: { stability: 18.2, difficulty: 4.1, reps: 5, lapses: 0, dueNow: true },
  },
  {
    id: 'v-serendipity',
    word: 'serendipity',
    phonetic: '/ˌser.ənˈdɪp.ə.ti/',
    pos: 'n.',
    meaningZh: '意外发现珍奇事物的运气；机缘巧合',
    meaningEn: 'the occurrence of finding valuable things not sought for',
    sentence: 'Finding that out-of-print edition in a quiet alley bookshop was pure serendipity.',
    sentenceZh: '在安静的小巷书店偶遇那本绝版书，纯粹是一场机缘巧合。',
    sourceApp: 'Safari',
    sourceTitle: 'Aeon — The Art of Slow Reading',
    lexiconTags: ['IELTS', 'GRE'],
    capturedTime: '11:30',
    dayOffset: 0,
    deck: 'daily',
    status: 'learning',
    memoryNoteZh: '源自童话《锡兰三王子》(Serendip)，形容“不期而遇的美好发现”。',
    memoryNoteEn: 'Coined from the fairy tale The Three Princes of Serendip.',
    wordBreakdown: [
      { token: 'out-of-print', lemma: 'out-of-print', pos: 'adj.', glossZh: '绝版的；不再印行的', glossEn: 'no longer published' },
      { token: 'serendipity', lemma: 'serendipity', pos: 'n.', glossZh: '机缘巧合；意外惊喜', glossEn: 'fortunate chance discovery', isTarget: true },
    ],
    wordFamily: [
      { form: 'serendipitous', pos: 'adj.', glossZh: '偶然发现的；机缘巧合的', glossEn: 'occurring by chance in a beneficial way' },
      { form: 'serendipitously', pos: 'adv.', glossZh: '机缘巧合地', glossEn: 'in a fortunate, unexpected manner' },
    ],
    fsrs: { stability: 4.5, difficulty: 5.6, reps: 2, lapses: 1, dueNow: true },
  },
  {
    id: 'v-ubiquitous',
    word: 'ubiquitous',
    phonetic: '/juːˈbɪk.wɪ.təs/',
    pos: 'adj.',
    meaningZh: '无处不在的，普遍存在的',
    meaningEn: 'present, appearing, or found everywhere',
    sentence: 'Local-first software is challenging the ubiquitous assumption that everything must live in the cloud.',
    sentenceZh: '本地优先软件正在挑战“一切都必须放在云端”这一无处不在的默认假设。',
    sourceApp: 'Chrome',
    sourceTitle: 'Ink & Switch — Local-First Software',
    lexiconTags: ['IELTS', 'TOEFL', 'GRE'],
    capturedTime: '10:12',
    dayOffset: 0,
    deck: 'book',
    status: 'review',
    memoryNoteZh: '拉丁语 ubique（处处、到处）+ -ous → 到处都有的。',
    memoryNoteEn: 'Latin ubique (everywhere) + -ous.',
    wordBreakdown: [
      { token: 'ubiquitous', lemma: 'ubiquitous', pos: 'adj.', glossZh: '无处不在的', glossEn: 'found everywhere', isTarget: true },
      { token: 'assumption', lemma: 'assumption', pos: 'n.', glossZh: '假设；默认前提', glossEn: 'something accepted as true without proof' },
    ],
    wordFamily: [
      { form: 'ubiquity', pos: 'n.', glossZh: '无处不在；普遍存在', glossEn: 'the fact of appearing everywhere' },
      { form: 'ubiquitously', pos: 'adv.', glossZh: '无处不在地', glossEn: 'in every place' },
    ],
    fsrs: { stability: 9.6, difficulty: 5.1, reps: 3, lapses: 0, dueNow: true },
  },
  {
    id: 'v-heuristic',
    word: 'heuristic',
    phonetic: '/hjʊəˈrɪs.tɪk/',
    pos: 'n. / adj.',
    meaningZh: '启发式方法；经验法则；启发式的',
    meaningEn: 'enabling discovery through practical rules of thumb rather than exhaustive search',
    sentence: 'A lightweight heuristic filters out password fields before any capture event fires.',
    sentenceZh: '轻量级启发式规则会在任何捕获事件触发前过滤掉密码输入框。',
    sourceApp: 'VS Code',
    sourceTitle: 'ClipboardFilter.swift — Security Guard',
    lexiconTags: ['Computing', 'GRE'],
    capturedTime: '09:05',
    dayOffset: 0,
    deck: 'book',
    status: 'new',
    memoryNoteZh: '与 Eureka（我发现了！）同源，意为“帮助快速发现/判断的经验法则”。',
    memoryNoteEn: 'Same Greek root as Eureka — a practical method to discover a good solution.',
    wordBreakdown: [
      { token: 'lightweight', lemma: 'lightweight', pos: 'adj.', glossZh: '轻量级的', glossEn: 'low overhead, simple' },
      { token: 'heuristic', lemma: 'heuristic', pos: 'n.', glossZh: '启发式规则；经验法则', glossEn: 'rule-of-thumb method', isTarget: true },
      { token: 'filters out', lemma: 'filter out', pos: 'v.', glossZh: '过滤掉；排除', glossEn: 'remove unwanted items' },
    ],
    wordFamily: [
      { form: 'heuristics', pos: 'n.', glossZh: '启发式算法/研究', glossEn: 'heuristic methods' },
      { form: 'heuristically', pos: 'adv.', glossZh: '启发式地', glossEn: 'by trial and practical rules' },
    ],
    fsrs: { stability: 2.1, difficulty: 6.2, reps: 1, lapses: 0, dueNow: true },
  },
  {
    id: 'v-ambiguous',
    word: 'ambiguous',
    phonetic: '/æmˈbɪɡ.ju.əs/',
    pos: 'adj.',
    meaningZh: '模棱两可的；含糊不清的；有歧义的',
    meaningEn: 'open to more than one interpretation; not having one obvious meaning',
    sentence: 'The API contract remained ambiguous until both teams agreed on nullability semantics.',
    sentenceZh: '在双方就空值语义达成一致前，这份接口契约一直存在歧义。',
    sourceApp: 'Preview',
    sourceTitle: 'RFC-9420 Draft.pdf',
    lexiconTags: ['CET-6', 'TOEFL', '考研'],
    capturedTime: '18:40',
    dayOffset: 1,
    deck: 'book',
    status: 'mastered',
    memoryNoteZh: 'ambi（两边）+ ag（驱使/走）→ 两边都能走 → 模棱两可的。',
    memoryNoteEn: 'ambi- (both ways) + agere (drive) — pulling in two directions.',
    wordBreakdown: [
      { token: 'ambiguous', lemma: 'ambiguous', pos: 'adj.', glossZh: '有歧义的；含糊的', glossEn: 'open to multiple meanings', isTarget: true },
      { token: 'semantics', lemma: 'semantics', pos: 'n.', glossZh: '语义；含义', glossEn: 'meaning in language or code' },
    ],
    wordFamily: [
      { form: 'ambiguity', pos: 'n.', glossZh: '歧义；模棱两可', glossEn: 'inexactness or double meaning' },
      { form: 'unambiguous', pos: 'adj.', glossZh: '明确的；无歧义的', glossEn: 'clear and not open to doubt' },
    ],
    fsrs: { stability: 42.0, difficulty: 3.2, reps: 7, lapses: 0, dueNow: false },
  },
];

export const READING_SAMPLES: ReadingSample[] = [
  {
    id: 'safari-essay',
    app: 'Safari',
    tabLabelZh: 'Safari · 英文随笔',
    tabLabelEn: 'Safari · Essay',
    windowTitle: 'theatlantic.com — Why Context Anchors Memory',
    paragraphs: [
      'Most flashcards strip away the cadence of the original prose, turning a living expression into a dry isolated entry.',
      'When we encounter a salient word inside an essay, our minds bind its meaning to the surrounding argument rather than a sterile list.',
      'Over months of unhurried reading, these quiet encounters compound into resilient vocabulary that surfaces effortlessly when you write.',
    ],
    candidates: {
      cadence: {
        word: 'cadence',
        phonetic: '/ˈkeɪ.dəns/',
        pos: 'n.',
        meaningZh: '节奏；韵律；语调的抑扬顿挫',
        meaningEn: 'a modulation or inflection of the voice; rhythmic flow',
        sentence: 'Most flashcards strip away the cadence of the original prose, turning a living expression into a dry isolated entry.',
        sentenceZh: '大多数闪卡剥离了原文的节奏与韵律，把鲜活的表达变成了干巴巴的孤立词条。',
        sourceApp: 'Safari',
        sourceTitle: 'The Atlantic — Why Context Anchors Memory',
        lexiconTags: ['IELTS', 'GRE'],
        memoryNoteZh: '词根 cad（落下）→ 声音起落的节律 → 韵律、节奏。',
        memoryNoteEn: 'From Latin cadere (to fall) — the rise and fall of rhythm.',
      },
      salient: {
        word: 'salient',
        phonetic: '/ˈseɪ.li.ənt/',
        pos: 'adj.',
        meaningZh: '显著的；突出的；最值得注意的',
        meaningEn: 'most noticeable or important',
        sentence: 'When we encounter a salient word inside an essay, our minds bind its meaning to the surrounding argument rather than a sterile list.',
        sentenceZh: '当我们在文章里遇见一个显著的词，大脑会把它的含义和上下文论证绑定在一起。',
        sourceApp: 'Safari',
        sourceTitle: 'The Atlantic — Why Context Anchors Memory',
        lexiconTags: ['TOEFL', 'GRE'],
        memoryNoteZh: '词根 sal（跳出）→ 一下子跳入眼帘的 → 显著的、突出的。',
        memoryNoteEn: 'From Latin salire (to leap) — leaping out to attention.',
      },
      resilient: {
        word: 'resilient',
        phonetic: '/rɪˈzɪl.jənt/',
        pos: 'adj.',
        meaningZh: '有韧性的；能迅速恢复的；牢固持久的',
        meaningEn: 'able to withstand or recover quickly; durable',
        sentence: 'Over months of unhurried reading, these quiet encounters compound into resilient vocabulary that surfaces effortlessly when you write.',
        sentenceZh: '经过数月从容的阅读，这些安静的偶遇会复利成牢固而有韧性的词汇记忆。',
        sourceApp: 'Safari',
        sourceTitle: 'The Atlantic — Why Context Anchors Memory',
        lexiconTags: ['CET-6', 'IELTS', 'Oxford 3000'],
        memoryNoteZh: 're-（回）+ sil（跳）→ 被压下后能弹回来的 → 有韧性的。',
        memoryNoteEn: 're- (back) + salire (leap) — springing back into shape.',
      },
    },
  },
  {
    id: 'preview-pdf',
    app: 'Preview',
    tabLabelZh: 'Preview · 论文 PDF',
    tabLabelEn: 'Preview · Research PDF',
    windowTitle: 'FSRS-v5-Memory-Scheduling.pdf — Page 4',
    paragraphs: [
      'Spaced repetition models often conflate item difficulty with transient fatigue during a single review session.',
      'By decoupling memory stability from retrieval probability, the scheduler can amortize review effort across months while preserving high recall.',
    ],
    candidates: {
      conflate: {
        word: 'conflate',
        phonetic: '/kənˈfleɪt/',
        pos: 'v.',
        meaningZh: '将（两个不同概念）混为一谈；合并',
        meaningEn: 'combine two or more texts, ideas, or sets of information into one',
        sentence: 'Spaced repetition models often conflate item difficulty with transient fatigue during a single review session.',
        sentenceZh: '间隔重复模型常常把条目本身的难度与单次复习中的短暂疲劳混为一谈。',
        sourceApp: 'Preview',
        sourceTitle: 'FSRS-v5-Memory-Scheduling.pdf',
        lexiconTags: ['GRE', 'TOEFL'],
        memoryNoteZh: 'con-（一起）+ flate（吹）→ 吹到一起揉成一团 → 混为一谈。',
        memoryNoteEn: 'con- (together) + flare (blow) — fusing distinct concepts.',
      },
      transient: {
        word: 'transient',
        phonetic: '/ˈtræn.zi.ənt/',
        pos: 'adj.',
        meaningZh: '短暂的；临时的；瞬态的',
        meaningEn: 'lasting only for a short time; impermanent',
        sentence: 'Spaced repetition models often conflate item difficulty with transient fatigue during a single review session.',
        sentenceZh: '间隔重复模型常常把条目本身的难度与单次复习中的短暂疲劳混为一谈。',
        sourceApp: 'Preview',
        sourceTitle: 'FSRS-v5-Memory-Scheduling.pdf',
        lexiconTags: ['IELTS', 'TOEFL', 'Medical'],
        memoryNoteZh: 'trans-（穿过）+ i（走）→ 走过即逝的 → 短暂的、瞬态的。',
        memoryNoteEn: 'trans- (across) + ire (go) — passing through quickly.',
      },
      amortize: {
        word: 'amortize',
        phonetic: '/ˈæm.ə.taɪz/',
        pos: 'v.',
        meaningZh: '分摊（成本/精力）；摊销',
        meaningEn: 'gradually spread out an initial cost or effort over a period',
        sentence: 'By decoupling memory stability from retrieval probability, the scheduler can amortize review effort across months while preserving high recall.',
        sentenceZh: '通过解耦记忆稳定性与提取概率，调度器可以将复习精力分摊到数月之中。',
        sourceApp: 'Preview',
        sourceTitle: 'FSRS-v5-Memory-Scheduling.pdf',
        lexiconTags: ['Computing', 'GRE'],
        memoryNoteZh: '算法分析中的“均摊时间复杂度”正是 amortized complexity。',
        memoryNoteEn: 'Widely used in finance and CS (amortized time complexity).',
      },
    },
  },
  {
    id: 'vscode-docs',
    app: 'VS Code',
    tabLabelZh: 'VS Code · 技术文档',
    tabLabelEn: 'VS Code · Tech Docs',
    windowTitle: 'SyncProtocol.md — Local-First Spec',
    paragraphs: [
      'Every lexicon import operation is designed to be idempotent so repeated imports never duplicate user notes or review intervals.',
      'Snapshots remain immutable once written to SQLite, allowing deterministic rollbacks during schema migrations.',
    ],
    candidates: {
      idempotent: {
        word: 'idempotent',
        phonetic: '/ˌaɪ.dəmˈpəʊ.tənt/',
        pos: 'adj.',
        meaningZh: '幂等的（多次执行与执行一次效果相同）',
        meaningEn: 'unchanged in value or effect when applied multiple times',
        sentence: 'Every lexicon import operation is designed to be idempotent so repeated imports never duplicate user notes or review intervals.',
        sentenceZh: '每次词库导入操作都设计为幂等的，重复导入绝不会产生重复笔记或覆盖复习间隔。',
        sourceApp: 'VS Code',
        sourceTitle: 'SyncProtocol.md',
        lexiconTags: ['Computing'],
        memoryNoteZh: 'idem（相同）+ potent（效力）→ 无论执行几次效力都相同。',
        memoryNoteEn: 'idem (same) + potent (power) — same outcome on retries.',
      },
      immutable: {
        word: 'immutable',
        phonetic: '/ɪˈmjuː.tə.bəl/',
        pos: 'adj.',
        meaningZh: '不可变的；永恒不变的',
        meaningEn: 'unchanging over time or unable to be changed',
        sentence: 'Snapshots remain immutable once written to SQLite, allowing deterministic rollbacks during schema migrations.',
        sentenceZh: '快照一旦写入 SQLite 即保持不可变，从而在数据结构迁移时支持确定性回滚。',
        sourceApp: 'VS Code',
        sourceTitle: 'SyncProtocol.md',
        lexiconTags: ['Computing', 'GRE', 'TOEFL'],
        memoryNoteZh: 'im-（不）+ mut（变化）+ -able → 不可更改的。',
        memoryNoteEn: 'im- (not) + mutare (change) + -able.',
      },
      deterministic: {
        word: 'deterministic',
        phonetic: '/dɪˌtɜː.mɪˈnɪs.tɪk/',
        pos: 'adj.',
        meaningZh: '确定性的（相同输入必然得到相同输出）',
        meaningEn: 'producing the exact same output from a given starting state',
        sentence: 'Snapshots remain immutable once written to SQLite, allowing deterministic rollbacks during schema migrations.',
        sentenceZh: '快照一旦写入 SQLite 即保持不可变，从而在数据结构迁移时支持确定性回滚。',
        sourceApp: 'VS Code',
        sourceTitle: 'SyncProtocol.md',
        lexiconTags: ['Computing', 'TOEFL'],
        memoryNoteZh: 'determine（决定）+ -istic → 结果完全由输入决定、无随机性。',
        memoryNoteEn: 'Predictable with zero randomness given the same inputs.',
      },
    },
  },
];

export const INITIAL_LEXICONS: LexiconItem[] = [
  {
    id: 'ielts',
    code: 'IELTS',
    nameZh: '雅思核心词库',
    nameEn: 'IELTS Core Vocabulary',
    category: 'exam',
    wordCount: 4520,
    installed: true,
    enabled: true,
    sampleWords: ['ephemeral', 'serendipity', 'ubiquitous', 'resilient', 'cadence'],
    descriptionZh: '覆盖雅思阅读与写作高频学术词汇，附带精准中文释义与音标。',
    descriptionEn: 'High-frequency academic words for IELTS reading and writing.',
  },
  {
    id: 'cet6',
    code: 'CET-6',
    nameZh: '大学英语六级',
    nameEn: 'CET-6 College English',
    category: 'exam',
    wordCount: 5400,
    installed: true,
    enabled: true,
    sampleWords: ['pragmatic', 'ambiguous', 'resilient', 'paradigm', 'coherent'],
    descriptionZh: '六级大纲词表与真题高频拓展词。',
    descriptionEn: 'Official CET-6 syllabus and past-paper high-frequency words.',
  },
  {
    id: 'gre',
    code: 'GRE',
    nameZh: 'GRE 进阶学术词库',
    nameEn: 'GRE Verbal & Academic',
    category: 'exam',
    wordCount: 7200,
    installed: true,
    enabled: true,
    sampleWords: ['ephemeral', 'conflate', 'salient', 'laconic', 'esoteric'],
    descriptionZh: '深度阅读与英文原版书常见高阶词汇。',
    descriptionEn: 'Advanced literary and analytical vocabulary for deep reading.',
  },
  {
    id: 'computing',
    code: 'Computing',
    nameZh: '计算机与软件工程英语',
    nameEn: 'Computing & Software Engineering',
    category: 'domain',
    wordCount: 2860,
    installed: true,
    enabled: true,
    sampleWords: ['heuristic', 'idempotent', 'immutable', 'deterministic', 'amortize'],
    descriptionZh: '专为读文档、RFC、源码注释和架构论文整理的计算机术语库。',
    descriptionEn: 'Curated terminology for docs, RFCs, code comments, and papers.',
  },
  {
    id: 'toefl',
    code: 'TOEFL',
    nameZh: '托福学科词汇',
    nameEn: 'TOEFL Academic',
    category: 'exam',
    wordCount: 4850,
    installed: true,
    enabled: true,
    sampleWords: ['ubiquitous', 'transient', 'salient', 'hypothesis', 'empirical'],
    descriptionZh: '涵盖自然科学、社会科学和人文讲座词汇。',
    descriptionEn: 'Academic lectures and reading across sciences and humanities.',
  },
  {
    id: 'oxford3000',
    code: 'Oxford 3000',
    nameZh: '牛津核心 3000',
    nameEn: 'Oxford 3000 Core',
    category: 'frequency',
    wordCount: 3000,
    installed: true,
    enabled: true,
    sampleWords: ['context', 'resilient', 'approach', 'balance', 'insight'],
    descriptionZh: '日常英文阅读最核心的高频基石词汇。',
    descriptionEn: 'Essential high-frequency core words for everyday English.',
  },
  {
    id: 'ky',
    code: '考研',
    nameZh: '考研英语大纲词汇',
    nameEn: 'Postgraduate Entrance Exam',
    category: 'exam',
    wordCount: 5500,
    installed: true,
    enabled: false,
    sampleWords: ['ambiguous', 'substantial', 'controversy', 'perspective'],
    descriptionZh: '考研英语一/二完整大纲词与熟词僻义。',
    descriptionEn: 'Complete Chinese postgraduate English syllabus.',
  },
  {
    id: 'medical',
    code: 'Medical',
    nameZh: '医学英语专业词库',
    nameEn: 'Medical English',
    category: 'domain',
    wordCount: 3420,
    installed: true,
    enabled: false,
    sampleWords: ['transient', 'pathology', 'etiology', 'homeostasis', 'prophylaxis'],
    descriptionZh: '面向医学文献、临床病理与药理阅读的专业词库。',
    descriptionEn: 'Specialized terms for medical literature and clinical reading.',
  },
  {
    id: 'cet4',
    code: 'CET-4',
    nameZh: '大学英语四级',
    nameEn: 'CET-4 College English',
    category: 'exam',
    wordCount: 4500,
    installed: true,
    enabled: false,
    sampleWords: ['capture', 'maintain', 'efficient', 'structure'],
    descriptionZh: '大学英语四级核心词汇。',
    descriptionEn: 'Core CET-4 college English vocabulary.',
  },
  {
    id: 'collins',
    code: 'Collins 3–5★',
    nameZh: '柯林斯 3–5 星高频词',
    nameEn: 'Collins 3–5 Star Frequency',
    category: 'frequency',
    wordCount: 6800,
    installed: false,
    enabled: false,
    sampleWords: ['notorious', 'subtle', 'coherent', 'nuance'],
    descriptionZh: '基于柯林斯词频星级精选的真实语料高频词。',
    descriptionEn: 'Corpus-ranked high-frequency vocabulary from Collins.',
  },
  {
    id: 'bnc-coca',
    code: 'BNC / COCA',
    nameZh: 'BNC / COCA 语料库词频',
    nameEn: 'BNC / COCA Corpus',
    category: 'frequency',
    wordCount: 12000,
    installed: false,
    enabled: false,
    sampleWords: ['ubiquitous', 'pragmatic', 'cadence', 'discourse'],
    descriptionZh: '当代英美语料库词频分级，辅助判断生词实用度。',
    descriptionEn: 'British & American corpus frequency rankings.',
  },
  {
    id: 'gaokao',
    code: '高考',
    nameZh: '高中与高考核心词',
    nameEn: 'High School / Gaokao',
    category: 'exam',
    wordCount: 3500,
    installed: false,
    enabled: false,
    sampleWords: ['context', 'memory', 'habit', 'explore'],
    descriptionZh: '高中阶段必备基础词汇。',
    descriptionEn: 'Standard high school English syllabus.',
  },
  {
    id: 'zhongkao',
    code: '中考',
    nameZh: '初中与中考基础词',
    nameEn: 'Middle School / Zhongkao',
    category: 'exam',
    wordCount: 1600,
    installed: false,
    enabled: false,
    sampleWords: ['read', 'word', 'note', 'review'],
    descriptionZh: '基础核心词汇，可用于快速过滤熟词。',
    descriptionEn: 'Foundational vocabulary useful for filtering known words.',
  },
];

export const TREND_DATA: Record<'5' | '30' | '90', TrendPoint[]> = {
  '5': [
    { label: '11/27', minutes: 22, words: 6, reviews: 18 },
    { label: '11/28', minutes: 34, words: 9, reviews: 27 },
    { label: '11/29', minutes: 19, words: 4, reviews: 14 },
    { label: '11/30', minutes: 41, words: 11, reviews: 32 },
    { label: '今天', minutes: 27, words: 5, reviews: 15 },
  ],
  '30': [
    { label: 'W1', minutes: 148, words: 36, reviews: 112 },
    { label: 'W2', minutes: 192, words: 44, reviews: 146 },
    { label: 'W3', minutes: 165, words: 38, reviews: 128 },
    { label: 'W4', minutes: 214, words: 52, reviews: 169 },
    { label: '本周', minutes: 143, words: 35, reviews: 106 },
  ],
  '90': [
    { label: '9月', minutes: 610, words: 142, reviews: 460 },
    { label: '10月', minutes: 745, words: 186, reviews: 590 },
    { label: '11月', minutes: 820, words: 205, reviews: 645 },
  ],
};

// Deterministic 6-month (24 weeks x 7 days) heatmap data
export function buildHeatmapData(): HeatmapCell[] {
  const cells: HeatmapCell[] = [];
  const startDate = new Date(2026, 5, 1); // June 1, 2026
  const totalWeeks = 24;
  for (let w = 0; w < totalWeeks; w++) {
    for (let d = 0; d < 7; d++) {
      const idx = w * 7 + d;
      const cur = new Date(startDate);
      cur.setDate(startDate.getDate() + idx);
      const seed = (idx * 37 + w * 13 + d * 7) % 19;
      const level: 0 | 1 | 2 | 3 | 4 =
        seed < 3 ? 0 : seed < 8 ? 1 : seed < 13 ? 2 : seed < 17 ? 3 : 4;
      const newWords = level === 0 ? 0 : level * 2 + (seed % 3);
      const reviews = level === 0 ? 0 : level * 7 + (seed % 5);
      const minutes = level === 0 ? 0 : level * 9 + (seed % 6);
      const yyyy = cur.getFullYear();
      const mm = String(cur.getMonth() + 1).padStart(2, '0');
      const dd = String(cur.getDate()).padStart(2, '0');
      cells.push({
        date: `${yyyy}-${mm}-${dd}`,
        monthIndex: Math.min(5, Math.floor(w / 4)),
        dayOfWeek: d,
        weekIndex: w,
        level,
        newWords,
        reviews,
        minutes,
      });
    }
  }
  return cells;
}

export const HEATMAP_CELLS = buildHeatmapData();
