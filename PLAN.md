# Heroine Kaho — Godot 4 幸存者 Demo 开发计划

## 1. 游戏定位
- **引擎**：Godot 4.x（`gl_compatibility` 渲染器，兼容 Godot 4.2 / 4.3 / 4.4）
- **风格**：Q版二头身纸片人 + 程序动画（移动时上下弹跳+左右微倾、水平翻转、受击闪白、粒子特效）
- **主角**：小宫果穗（Heroine / Climax Girls 白色披风英雄礼服）
- **武器系统（源自《絶対正義 EVERY DAY》Justice V 英雄团）**：
  1. **正义之剑（Justice Sword / 红）**：初始武器，向最近敌人挥出红色剑气斩击（穿透扇形/弧光）
  2. **正义射线枪（Justice Blaster / 蓝）**：向最近敌人发射高速蓝色激光弹
  3. **正义双匕首（Twin Daggers / 绿）**：向移动方向/四周快速投掷穿透绿色匕首
  4. **正义长镰（Justice Scythe / 橙）**：绕果穗高速公转的橙色回旋大镰刀（护身圈）
  5. **正义星杖（Justice Rod / 粉）**：随机在敌人头顶召唤粉色正义星光落雷（范围爆炸）
  - **超武进化**：满级武器 + 对应被动道具自动进化为「绝对正义」强化版！
- **敌人与 Boss（源自 デビ太郎 vs ジャスティスV）**：
  - **小怪 1**：小德比太郎（デビ太郎）— 紫色恶魔史莱姆，数量多、中速追击
  - **小怪 2**：特摄杂兵 — 经典特摄小兵，成群包抄
  - **精英怪**：巨型德比太郎 — 体型大、血量高、掉落大量经验/回血便当
  - **Boss（3 分钟登场，Demo 节奏紧凑）**：制作人（P）— 冲刺 + 发射名片弹幕，击败即胜利！

## 2. 目录结构与模块分工
```
e:/HeroineKaho/
├── project.godot              # 项目配置（Antigravity）
├── PLAN.md                    # 本计划文档
├── assets/
│   ├── sprites/               # Q版角色、敌人、武器、宝石、地形贴图（Antigravity + image-generator + Python后处理）
│   └── audio/                 # 音效与BGM（Antigravity + Python合成）
├── scenes/
│   ├── main.tscn              # 主游戏场景（地面、玩家、刷怪器、UI、音频）
│   ├── player.tscn            # 果穗主角场景
│   ├── enemy.tscn             # 通用敌人场景（支持小怪/精英/Boss配置）
│   ├── projectile.tscn        # 通用投射物/特效场景
│   ├── pickup.tscn            # 经验宝石/回血道具场景
│   └── damage_number.tscn     # 伤害飘字场景
└── scripts/
    ├── game_data.gd           # Autoload: 武器/被动/敌人/波次静态数据表（Antigravity）
    ├── audio_manager.gd       # Autoload: SFX 池化播放与音高递增 + BGM 循环（Antigravity）
    ├── main.gd                # 主循环、计时器、刷怪波次、升级三选一、胜负结算（Codex）
    ├── player.gd              # 移动、Q版弹跳动画、血量、无敌帧、经验吸附、受击闪白（Codex）
    ├── weapon_manager.gd      # 5种Justice V武器冷却、发射逻辑、升级与超武进化（Codex）
    ├── enemy.gd               # 追击、软碰撞推开、Boss弹幕/冲刺AI、受击闪白与掉落（Codex）
    ├── projectile.gd          # 剑气/激光/匕首/公转镰刀/范围落雷行为（Codex）
    ├── pickup.gd              # 经验宝石与回血便当吸附（Antigravity）
    ├── damage_number.gd       # 伤害飘字动画（Antigravity）
    └── hud.gd                 # 血条、经验条、计时器、击杀数、升级三选一面板、暂停与结算UI（Codex）
```

## 3. Team 分工规则
- **Antigravity（主控）**：美术生成与扣图处理、音效与 BGM 合成、`project.godot`、`game_data.gd`、`audio_manager.gd`、基础小场景与最终整合验收。
- **Codex (`gpt-6.3-astra` 轻度)**：核心玩法脚本实现（`player.gd`、`weapon_manager.gd`、`enemy.gd`、`projectile.gd`、`main.gd`、`hud.gd`）。
- **DeepSeek Harness (`deepseek4.1flash-1214`)**：对全部 `.gd` 和 `.tscn` 进行只读代码审查（检查 Godot 4 语法错误、信号连接、节点路径一致性、空指针与数值问题）。
