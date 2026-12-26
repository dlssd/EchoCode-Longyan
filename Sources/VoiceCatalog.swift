import Foundation

enum VoiceCategory: String, CaseIterable, Identifiable, Codable {
  case all = "全部"
  case favorites = "收藏"
  case featured = "推荐精选"
  case narration = "旁白科普"
  case companion = "温暖陪伴"
  case story = "有声故事"
  case dialect = "方言多语"
  case character = "童声角色"
  case english = "英文双语"
  case custom = "自定义"
  var id: String { rawValue }
}

struct VoiceProfile: Identifiable, Codable, Hashable {
  var id: String
  var name: String
  var model: String
  var gender: String
  var category: VoiceCategory
  var traits: String
  var scenario: String
  var sampleURL: String
  var isCustom: Bool = false

  var displayLabel: String {
    "\(name) · \(gender) · \(traits)"
  }
}

enum TonePreset: String, CaseIterable, Identifiable, Codable {
  case none = "原声自然"
  case science = "科普讲解"
  case chat = "自然聊天"
  case warm = "温柔陪伴"
  case brief = "干练汇报"
  case story = "故事旁白"
  case lively = "热情活力"
  case news = "新闻播报"
  case custom = "自定义指令"

  var id: String { rawValue }

  var summary: String {
    switch self {
    case .none: return "不附带指令，最贴近音色原声"
    case .science: return "清晰有条理，适合教程与知识科普"
    case .chat: return "像朋友同事面对面聊，避免播音腔"
    case .warm: return "语速轻柔带笑意，适合情感与陪伴"
    case .brief: return "干脆利落，突出数字与核心结论"
    case .story: return "有画面感与抑扬顿挫，适合叙事"
    case .lively: return "轻快元气，适合开场吸睛与推荐"
    case .news: return "平稳庄重，吐字清晰工整"
    case .custom: return "用自然语言描述语气、情绪或方言"
    }
  }

  var instruction: String {
    switch self {
    case .none:
      return ""
    case .science:
      return "用清晰自然的普通话讲解科普，条理分明，重点词略微加重，节奏明快不拖沓。"
    case .chat:
      return "用自然普通话轻松聊天，语调有起伏，重点前稍作停顿，避免机械播音腔。"
    case .warm:
      return "用温柔亲切的普通话轻声说，带一点笑意，温暖有耐心，短句间留出自然呼吸。"
    case .brief:
      return "用干练清晰的普通话汇报重点，数字与转折自然加重，句末利落不拖音。"
    case .story:
      return "用有画面感的普通话娓娓道来，抑扬顿挫自然，关键处适当放慢增强代入感。"
    case .lively:
      return "用轻快热情的普通话表达，元气饱满有感染力，语气上扬活泼。"
    case .news:
      return "用标准沉稳的普通话播报，吐字清晰稳定，语气客观大方。"
    case .custom:
      return ""
    }
  }
}

struct EmotionTag: Identifiable, Hashable {
  let id: String
  let tag: String
  let label: String
  let hint: String

  static let presets: [EmotionTag] = [
    EmotionTag(id: "excited", tag: "[excited]", label: "兴奋", hint: "后续语句切换为兴奋语气"),
    EmotionTag(id: "curious", tag: "[curious]", label: "好奇", hint: "后续语句带好奇发问感"),
    EmotionTag(id: "serious", tag: "[serious]", label: "严肃", hint: "后续语句切换为认真严肃"),
    EmotionTag(id: "amazed", tag: "[amazed]", label: "惊叹", hint: "后续语句带惊喜赞叹感"),
    EmotionTag(id: "empathetic", tag: "[empathetic]", label: "共情", hint: "后续语句更柔和共情"),
    EmotionTag(id: "fast", tag: "[very fast]", label: "加快", hint: "后续语句明显加快节奏"),
    EmotionTag(id: "slow", tag: "[very slowly]", label: "放慢", hint: "后续语句放慢强调重点"),
    EmotionTag(id: "whispers", tag: "[whispers]", label: "轻声", hint: "低声耳语效果"),
    EmotionTag(id: "laugh", tag: "[laughing]", label: "笑声", hint: "在当前位置插入自然大笑"),
    EmotionTag(id: "giggles", tag: "[giggles]", label: "轻笑", hint: "在当前位置插入咯咯轻笑"),
    EmotionTag(id: "sigh", tag: "[sighing]", label: "叹气", hint: "在当前位置插入轻叹"),
    EmotionTag(id: "gasp", tag: "[gasp]", label: "惊讶吸气", hint: "在当前位置插入倒吸气"),
  ]
}

enum VoiceCatalog {
  static let defaultModel = "qwen-audio-3.1-tts-flash"
  static let supportedModels = [
    "qwen-audio-3.1-tts-flash",
    "qwen-audio-3.1-tts-plus",
  ]

  private static let base = "https://g-adoc.alcasset.com/media/maas_docs/sfm-cn/common/audios/6a4b3c2d1e0f"

  private static func v(
    _ id: String, _ name: String, _ gender: String, _ cat: VoiceCategory,
    _ traits: String, _ scenario: String, _ suffix: String
  ) -> VoiceProfile {
    VoiceProfile(
      id: id, name: name, model: defaultModel, gender: gender, category: cat,
      traits: traits, scenario: scenario, sampleURL: base + suffix + ".wav", isCustom: false)
  }

  /// Official qwen-audio-3.1-tts-flash system voices (verified against Alibaba Cloud Bailian docs).
  /// All voices below support SSML, natural-language instruction control, and word-level timestamps.
  static let builtIn: [VoiceProfile] = [
    // --- 推荐精选 (Pinned at top, Longyan first!) ---
    v("longyan_v3.1", "龙颜", "女", .featured, "温暖、自然、亲切", "默认招牌 · 科普解说、日常陪伴", "93c5"),
    v("yuxiaoyun_v3.1", "于小云", "女", .featured, "元气、亲切、自然", "科普旁白、广告营销、广播", "9cfd"),
    v("xieshurou_v3.1", "谢舒柔", "女", .featured, "柔和、自然、知性", "科普解说、有声书、旁白", "9cf5"),
    v("anmingyuan_v3.1", "安明远", "男", .featured, "清亮、自然", "男声科普、有声书、旁白", "9cf1"),
    v("longshu_v3.1", "龙书", "男", .featured, "沉稳、磁性", "深度科普、新闻播报、解说", "93df"),
    v("longanhuan_v3.1", "龙安欢", "女", .featured, "活泼、开朗、支持方言", "轻快口播 · 支持重庆话/宁波话/韩语", "9ced"),
    v("longze_v3.1", "龙泽", "男", .featured, "温暖、元气、自然", "亲切男声、日常交流、讲解", "93de"),
    v("xunanchuan_v3.1", "许南川", "男", .featured, "磁性、真诚、支持方言", "故事旁白 · 支持东北话/甘肃话/法语", "9cf9"),
    v("longanlingxin_v3.1", "龙安灵心", "女", .featured, "温柔、细腻、支持方言", "情感陪伴 · 支持上海话/陕西话/云南话", "9ce1"),
    v("longanfengyue_v3.1", "龙安风悦", "女", .featured, "标准、流畅、支持方言", "标准女声 · 支持东北话/日语/越南语", "9ce4"),
    v("baianran_v3.1", "白安然", "女", .featured, "低沉、浑厚、气声", "纪录片配音讲解、深度旁白", "9c01"),
    v("longshuo_v3.1", "龙硕", "男", .featured, "博才、干练", "科技科普、新闻播报、商业解说", "93d2"),

    // --- 旁白科普 / 新闻 / 语音助手 ---
    v("anxiaolan_v3.1", "安小岚", "女", .narration, "清甜、纯净", "有声书、旁白、新闻播报", "9cf7"),
    v("xuyuyuan_v3.1", "许玉远", "女", .narration, "知性、成熟、质感", "科普旁白、新闻播报、营销", "9c0a"),
    v("anruorou_v3.1", "安若柔", "女", .narration, "气声、知性", "旁白、语音助手", "9c09"),
    v("wenhuaizhi_v3.1", "闻怀之", "女", .narration, "稳重、成熟", "深度旁白、有声书、新闻播报", "9c08"),
    v("xiaoxingzhi_v3.1", "萧行之", "女", .narration, "端庄、贵气", "新闻播报、文化旁白", "9c0f"),
    v("guyunshu_v3.1", "顾云舒", "女", .narration, "成熟、稳重", "音乐电台、有声书、旁白", "9c0e"),
    v("huozhuoshi_v3.1", "霍拙石", "男", .narration, "清亮、挺拔", "男声旁白、有声书、广告", "9c0d"),
    v("xuyanchu_v3.1", "许言初", "女", .narration, "沉稳、磁性", "新闻播报、深度解读", "9c00"),
    v("wenhuaiqing_v3.1", "温怀清", "女", .narration, "清亮、柔和", "儿童故事、新闻播报、助手", "9cf0"),
    v("baiqinglan_v3.1", "白清岚", "女", .narration, "明亮、清纯", "语音助手、清晰解说", "9c0b"),
    v("longjing_v3.1", "龙婧", "女", .narration, "质感、沉稳", "新闻播报、专业解说", "93c7"),
    v("longxiaobai_v3.1", "龙小白", "女", .narration, "磁性、质感", "新闻播报、知识口播", "93c4"),
    v("loongstella_v3.1", "Stella", "女", .narration, "飒爽、利落", "快节奏科普、新闻播报", "9c38"),
    v("longanli_v3.1", "龙安莉", "女", .narration, "利落、从容", "语音助手、产品演示", "9c3c"),
    v("longanwen_v3.1", "龙安温", "女", .narration, "优雅、知性", "产品讲解、语音助手", "9c33"),
    v("longanlang_v3.1", "龙安朗", "男", .narration, "清爽、利落", "科技讲解、语音助手", "9c32"),
    v("longxiaoxia_v3.1", "龙小夏", "女", .narration, "沉稳、权威", "官方公告、权威解读", "9c31"),
    v("longanchong_v3.1", "龙安冲", "男", .narration, "激情、高能", "种草带货、快节奏安利", "9c30"),

    // --- 温暖陪伴 / 活泼女声 / 亲切男声 ---
    v("yeqinghe_v3.1", "叶清禾", "女", .companion, "亲切、温柔", "有声书、温柔旁白、客服", "9c0c"),
    v("xiaxiaochen_v3.1", "夏小晨", "女", .companion, "元气、明亮", "短视频口播、广告、有声书", "9cf2"),
    v("qiaoxiaojiao_v3.1", "乔小娇", "女", .companion, "俏丽、可爱", "轻松娱乐、有声书", "9cfc"),
    v("yunhuanhuan_v3.1", "云欢欢", "女", .companion, "高亢、热情", "活力解说、趣味科普", "9c03"),
    v("xuxiaoqiao_v3.1", "徐小俏", "女", .companion, "自然、俏皮", "趣味解说、有声书、旁白", "9c02"),
    v("yezhiqing_v3.1", "叶知晴", "女", .companion, "轻快、自然", "儿童故事、轻松口播", "9c05"),
    v("anyuqing_v3.1", "安语晴", "女", .companion, "甜美、灵动", "旁白、语音助手", "9c1a"),
    v("linxiaoling_v3.1", "林小灵", "女", .companion, "甜妹、清脆", "语音助手、二次元风格", "93c1"),
    v("longfeifei_v3.1", "龙菲菲", "女", .companion, "甜美、亲和", "轻松陪伴、Vlog 旁白", "93c0"),
    v("longqiang_v3.1", "龙嫱", "女", .companion, "浪漫、风情", "情感电台、故事角色", "93c6"),
    v("longanlingxi_v3.1", "龙安灵希", "女", .companion, "可爱、甜美", "精品中文、日常陪伴", "9c2f"),
    v("longyingtao_v3.1", "龙应桃", "女", .companion, "温柔、淡定", "客服讲解、舒缓旁白", "9c2e"),
    v("longanya_v3.1", "龙安雅", "女", .companion, "高雅、气质", "人文艺术、高端解说", "9c2d"),
    v("longwan_v3.1", "龙婉", "女", .companion, "细腻、柔声", "情感故事、温柔旁白", "9c2c"),
    v("longxing_v3.1", "龙星", "女", .companion, "温婉、邻家", "生活 Vlog、亲切口播", "9c23"),
    v("longhua_v3.1", "龙华", "女", .companion, "元气、甜美", "轻快口播、社交陪伴", "9c22"),
    v("longanyang_v3.1", "龙安洋", "男", .companion, "阳光、大男孩", "标杆男声、年轻化科普", "9c26"),
    v("longcheng_v3.1", "龙橙", "男", .companion, "智慧、磁性", "科技分析、男声解说", "93da"),
    v("longshao_v3.1", "龙邵", "男", .companion, "积极、元气", "活力男声、视频口播", "93d8"),
    v("longtian_v3.1", "龙天", "男", .companion, "磁性、理智", "理性分析、深度科普", "93d1"),
    v("longxiaocheng_v3.1", "龙小诚", "男", .companion, "磁性、低音", "低音炮、氛围感旁白", "93d0"),
    v("longanzhi_v3.1", "龙安智", "男", .companion, "睿智、轻熟", "职场科普、轻熟男声", "9c20"),
    v("longhan_v3.1", "龙寒", "男", .companion, "温暖、深情", "情感故事、治愈电台", "9c21"),
    v("longhao_v3.1", "龙浩", "男", .companion, "深沉、文艺", "文艺独白、剧情配音", "93dd"),
    v("longzhe_v3.1", "龙哲", "男", .companion, "憨厚、大暖男", "幽默情景、日常陪伴", "9c27"),

    // --- 有声故事 / 文化诗词 ---
    v("longsanshu_v3.1", "龙三叔", "男", .story, "沉稳、质感", "纪录片、有声书、悬疑历史", "9c3d"),
    v("longyue_v3.1", "龙悦", "女", .story, "温暖、磁性", "有声书、娓娓道来", "93db"),
    v("longyuan_v3.1", "龙媛", "女", .story, "温暖、治愈", "治愈系有声书、散文朗读", "9c3f"),
    v("longmiao_v3.1", "龙妙", "女", .story, "抑扬顿挫", "故事演播、戏剧张力", "9c3e"),
    v("longnan_v3.1", "龙楠", "男", .story, "睿智、从容", "人物传记、有声书", "93d3"),
    v("longjin_v3.1", "龙津", "男", .story, "优雅、温润", "国学诗词、文化讲解", "93dc"),
    v("libai_v3.1", "李白", "男", .story, "古风、豪迈", "诗词朗诵、历史文化", "9c25"),

    // --- 方言与特色口音 ---
    v("longlaotie_v3.1", "龙老铁", "男", .dialect, "东北话、直率", "幽默段子、东北风味口播", "93d9"),
    v("andi_v3.1", "安迪", "男", .dialect, "ABC 口音", "中英混杂、海外生活分享", "9c1b"),

    // --- 童声与特色角色 ---
    v("longhuohuo_v3.1", "龙火火", "男", .character, "顽皮少年音", "动画角色、热血少年", "9c28"),
    v("longanyuanfei_v3.1", "龙安元妃", "女", .character, "高傲妃子音", "古装剧情、角色扮演", "9c2a"),
    v("longke_v3.1", "龙可", "童声", .character, "懵懂可爱", "儿童角色、趣味问答", "93d7"),
    v("longniuniu_v3.1", "龙牛牛", "童声", .character, "阳光男童", "儿童科普、绘本故事", "9c3b"),
    v("longjielidou_v3.1", "龙杰力豆", "童声", .character, "天真男童", "儿童陪伴、萌娃角色", "9c29"),
    v("longshanshan_v3.1", "龙闪闪", "童声", .character, "戏剧化童声", "儿童有声书、动画配音", "9c3a"),
    v("longpaopao_v3.1", "龙泡泡", "童声", .character, "泡泡童音", "儿童故事、活泼角色", "9c39"),
    v("longling_v3.1", "龙铃", "童声", .character, "稚气女童", "呆萌童声、情景对话", "9c24"),

    // --- 英文与双语 ---
    v("loongbella_v3.1", "Bella", "女", .english, "干练、磁性、中英双语", "双语新闻、国际科技解说", "93d6"),
    v("Emily_v3.1", "Emily", "女", .english, "英式女声", "英音旁白、英文教程", "9c19"),
    v("Luna_v3.1", "Luna", "女", .english, "英式女声", "优雅英音、故事解说", "9c18"),
    v("Eric_v3.1", "Eric", "男", .english, "英式男声", "英伦男声、纪录片旁白", "9c1f"),
    v("Luca_v3.1", "Luca", "男", .english, "英式男声", "清晰英音、教学配音", "9c1e"),
    v("Ava_v3.1", "Ava", "女", .english, "美式女声", "自然美音、短视频解说", "9c13"),
    v("Abby_v3.1", "Abby", "女", .english, "美式女声", "清晰美音、产品介绍", "9c1d"),
    v("Annie_v3.1", "Annie", "女", .english, "美式女声", "亲和美音、日常对话", "9c1c"),
    v("Beth_v3.1", "Beth", "女", .english, "美式女声", "沉稳美音、讲解旁白", "9c12"),
    v("Betty_v3.1", "Betty", "女", .english, "美式女声", "温暖美音、有声阅读", "9c11"),
    v("Cally_v3.1", "Cally", "女", .english, "美式女声", "轻快美音、Vlog 旁白", "9c10"),
    v("Cindy_v3.1", "Cindy", "女", .english, "美式女声", "干练美音、商业汇报", "9c17"),
    v("Donna_v3.1", "Donna", "女", .english, "美式女声", "知性美音、课程讲解", "9c16"),
    v("Andy_v3.1", "Andy", "男", .english, "美式男声", "标准美音男声、科技评测", "9c15"),
    v("Brian_v3.1", "Brian", "男", .english, "美式男声", "沉稳美音、旁白解说", "9c14"),
    v("David_v3.1", "David", "男", .english, "美式男声", "大气美音、纪录片旁白", "9c2b"),
  ]

  static func weightedLength(_ text: String) -> Int {
    var total = 0
    for scalar in text.unicodeScalars {
      // Bailian instruction length rule: CJK characters count as 2, others as 1.
      let v = scalar.value
      let isCJK =
        (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v)
        || (0xF900...0xFAFF).contains(v) || (0x20000...0x2A6DF).contains(v)
      total += isCJK ? 2 : 1
    }
    return total
  }

  static func clampInstruction(_ text: String, maxWeighted: Int = 100) -> String {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "" }
    var total = 0
    var out = ""
    for ch in trimmed {
      let cost = weightedLength(String(ch))
      if total + cost > maxWeighted { break }
      out.append(ch)
      total += cost
    }
    return out
  }
}
