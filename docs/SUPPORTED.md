# Supported games / 支持的游戏

Generated from `dm/games/*/game.tsv` by `dm/tools/supported_list.py` — do not edit by hand.  
本页由 `dm/tools/supported_list.py` 从 `dm/games/*/game.tsv` 生成，请勿手动修改。

**488 款游戏。** 文件名不重要——打包器从包内容识别游戏，在下表里对上 title ID 就够了。

- **IPA 体积** ≈ 你的 NSP/XCI 体积 + 约 16 MB（壳本身）。游戏文件在包里是原样存放的，不再压缩。
- **首次启动**要编译着色器：打包时只把 Switch 的着色器翻译成 Metal 源码，编译在手机上做（之后有缓存）。几秒到大作几分钟，启动时有进度页。
- **内存**：iOS 给不带 entitlement 的应用约 3.4 GB；本项目的壳在构建时已请求提高上限，侧载工具保留该权限后可用到 6–8 GB。
- 表内是本仓库带参数、并且打包器跟随其快照验证过的游戏。**不在表内**的游戏，打包器会尝试从上游取它的参数并尽力打包（未经本仓库验证，可能跑不起来），不会产出半成品 IPA。
- **标着「暂不支持」的游戏**：着色器压在只有游戏自己的解码器能解的容器里，而那段代码是 Switch 的 arm64 机器码。**打包器用 `tools/gamedec.exe` 跑它**（ARMeilleure 解释执行，`--tools` 指向工具目录即可），两条路都接上了：Trinity 包（宝可梦 Z-A）、PlatinumGames PKZ（猎天使魔女 3），以及 Unreal 的 pak 与 IoStore（FF RESONANCE、歧路旅人 0）。只剩 LZ5 一种还标着：`LZ5_decompress_safe` 每次从游戏自己的 malloc 取 512 KB，而那个分配器要 SDK 启动后才存在，工具还没把 SDK 起到那一步。标着的会被打包器在拆着色器那步停下并说明，不会产出装上去却画不出东西的半成品。详见 README 的「要用游戏自己的解码器的游戏」。
- **标着「暂不支持（多程序合集）」的游戏**：一个应用里装了多个程序（《超级马力欧 3D 收藏集》= 启动器 + 马力欧 64 + 阳光；银河那一版是 32 位 ARM，Mac 上也跑不了）。上游的做法是把每个程序的参数编成一张表，启动器用 `oe::ExecuteProgram` 换程序；**本项目的壳一个应用只跑一个程序**，打进去启动器能起，点进去就停了。**打包器读到这种 profile 会直接停下并说明**，不会产出半成品。
- **标着「需抓一次」的游戏**：着色器只在游戏跑起来时才生成，没有文件可拆。先用手机装一个不带画面的包抓一次，再打第二遍——**不需要 Mac**，Windows + 手机就够。步骤见 `docs/CAPTURE.zh-CN.md`。

| 游戏 | Title ID | 已验证版本 | 特性 |
|---|---|---|---|
| 13 Sentinels: Aegis Rim | `01003FC01670C000` | 1.10 |  |
| 13 Sentinels: Aegis Rim (Asia) | `01008D7016438000` | 1.00 |  |
| 13 Sentinels: Aegis Rim (Japan) | `010045C014650000` | 1.00 |  |
| A Little to the Left | `0100354017668000` | 3.6.0 | 60 fps |
| Absolum | `0100A83022A22000` | 1.1.2（也可 1.1.1） |  |
| Ace Angler: Fishing Spirits | `01007C50132C8000` | 1.2.3 |  |
| Ace Attorney Investigations Collection | `010005501E68C000` | 1.0.0.2 |  |
| ACE COMBAT™7: SKIES UNKNOWN DELUXE EDITION | `010039301B7E0000` | 1.0.0 | 60 fps |
| ACE COMBAT™7: SKIES UNKNOWN DELUXE EDITION | `0100E3401D660000` | 1.0.0 | 60 fps |
| Advance Wars 1+2: Re-Boot Camp | `0100300012F2A000` | 1.0.0 |  |
| AI: THE SOMNIUM FILES | `010089B00D09C000` | 1.0.1 |  |
| AI: THE SOMNIUM FILES - nirvanA Initiative | `0100713016CCC000` | 1.0.2 |  |
| Alien: Isolation | `010075D00E8BA000` | 1.1.5_64113 | 60 fps |
| Animal Crossing: New Horizons | `01006F8002326000` | 3.0.3 |  |
| ANIMAL WELL | `010020D01AD24000` | 1.0.10 |  |
| Another Crab's Treasure | `0100A21017C42000` | 2.0.001.6 | 60 fps |
| Aokana - Four Rhythms Across the Blue | `0100990011866000` | 1.01 |  |
| Apollo Justice: Ace Attorney Trilogy | `010020D01B890000` | 1.0.1 | 60 fps |
| Assassin's Creed® Ⅲ Remastered | `01007F600B134000` | 1.0.0 | 60 fps |
| Assassin’s Creed® The Ezio Collection | `0100670014482000` | 1.3 | 60 fps · 暂不支持（多程序合集） |
| ASTRAL CHAIN | `01007300020FA000` | 1.0.1 | 60 fps |
| Atelier Ryza 2: Lost Legends & the Secret Fairy | `01009A9012022000` | 1.0.7 |  |
| Atelier Ryza 2: Lost Legends & the Secret Fairy DX | `01004D5023B32000` | 1.1.0 | 60 fps |
| Atelier Ryza 3: Alchemist of the End & the Secret Key | `010095E018944000` | 1.6.0 | 60 fps |
| Atelier Ryza: Ever Darkness & the Secret Hideout DX | `0100199023B2E000` | 1.2.0 | 60 fps |
| Avatar Legends™: The Fighting Game | `0100CBB027BA4000` | 1.0.5 |  |
| Axiom Verge | `0100052004384000` | 1.0.3 |  |
| Baba Is You | `01002CD00A51C000` | 1.0.12 |  |
| Balatro | `0100CD801CE5E000` | 1.1.3 | handheld |
| BALL x PIT | `010086A022444000` | 1.293 |  |
| Bastion | `010038600B27E000` | 1.0.0 |  |
| Baten Kaitos I & II HD Remaster | `0100C07018CA6000` | 1.0.3 | 暂不支持（多程序合集） |
| Batman: Arkham Asylum | `0100E870163CA000` | 1.0.1 |  |
| Batman: Arkham City | `01003F00163CE000` | 1.0.2 | 60 fps |
| Batman: Arkham Knight | `0100ACD0163D0000` | 1.0.5 | 60 fps |
| Bayonetta | `010076F0049A2000` | 1.1 |  |
| Bayonetta 2 | `01007960049A0000` | 1.2 |  |
| Bayonetta 3 | `01004A4010FEA000` | 1.2.0 |  |
| Bayonetta Origins: Cereza and the Lost Demon | `0100CF5010FEC000` | 1.0.0 |  |
| Beyond Good & Evil - 20th Anniversary Edition | `0100E0A01DD20000` | 1.0.1 |  |
| Big Brain Academy: Brain vs. Brain | `0100620012D6E000` | 1.2.0 | handheld |
| BioShock 2 Remastered | `01002620102C6000` | 1.0.2 | 60 fps |
| BioShock Infinite: The Complete Edition | `0100D560102C8000` | 1.0.2 | 60 fps |
| BioShock Remastered | `0100AD10102B2000` | 1.0.2 | 60 fps |
| Blasphemous | `0100698009C6E000` | 1.0.8 |  |
| Blasphemous 2 | `010040801A4C8000` | 1.0.8 |  |
| Bloodstained: Curse of the Moon | `01004B800AF5A000` | 1.1.1 |  |
| Bloodstained: Curse of the Moon 2 | `01004680124E6000` | 1.3.2 |  |
| Bloodstained: Ritual of the Night | `0100BF500207C000` | 1.60 | 60 fps |
| BLUE REFLECTION Quartet | `0100DBD024EF6000` | 1.0.0 | 暂不支持（多程序合集） |
| Bluey's Happy Snaps | `01005970258FE000` | 1.0.6 | 60 fps |
| Bluey's Quest For The Gold Pen | `0100EF802631A000` | 1.0.4 |  |
| Bluey: The Videogame | `01008C2019598000` | 1.0.13 |  |
| Boomerang Fu | `010081A00EE62000` | 1.3.7 |  |
| Borderlands 2: Game of the Year Edition | `010096F00FF22000` | 1.0.2 |  |
| Borderlands 3 | `01009970122E4000` | 1.0.3 |  |
| Borderlands: Game of the Year Edition | `010064800F66A000` | 1.0.2 | 60 fps |
| Brain Memory Training Academy | `0100F5D01DA3A000` | 1.0.0 |  |
| BRAVELY DEFAULT Ⅱ | `01006DC010326000` | 1.0.0 | 60 fps |
| Bridge Constructor Portal | `010016E004796000` | 1.1 | handheld |
| Brotato | `01002EF01A316000` | 1.1.15.4 |  |
| Burnout Paradise Remastered | `0100DBF01000A000` | 1.0.0 |  |
| Cadence of Hyrule: Crypt of the NecroDancer featuring The Legend of Zelda | `01000B900D8B0000` | 1.5.0 |  |
| Capcom Arcade 2nd Stadium | `0100DC60167B4000` | 1.0.5 |  |
| Capcom Arcade Stadium | `01001E0013208000` | 1.0.9 |  |
| CAPCOM BEAT 'EM UP BUNDLE | `010094E00B52E000` | 1.0.1 |  |
| CAPCOM FIGHTING COLLECTION | `01002DD016E50000` | 1.0.5 |  |
| Captain Toad: Treasure Tracker | `01009BF0072D4000` | 1.4.2 | handheld |
| CAPTAIN TSUBASA 2: WORLD FIGHTERS | `01009720213B0000` | 1.0.6 | 60 fps |
| Castlevania Dominus Collection | `0100FA501AF90000` | 1.3.1 |  |
| Castlevania: Belmont's Curse | `0100BA4026E94000` | 1.1.0 |  |
| Catherine: Full Body | `0100BF00112C0000` | 1.0.1a |  |
| Celeste | `01002B30028F6000` | 1.4.1.1 |  |
| Chained Echoes | `0100C510166F0000` | 1.1.1 |  |
| CHRONO CROSS: THE RADICAL DREAMERS EDITION | `0100AC20128AC000` | 1.0.3 | 暂不支持（多程序合集） |
| Clubhouse Games: 51 Worldwide Classics | `010047700D540000` | 1.0.0 | handheld |
| Core Keeper | `010070201D1BA000` | 1.3.0.5 | 60 fps |
| Cozy Land | `0100777022394000` | 1.0.0 |  |
| Crash™ Team Racing Nitro-Fueled | `0100F9F00C696000` | 1.0.15 | 60 fps |
| Cult of the Lamb | `01002E7016C46000` | 1.5.28 |  |
| Cuphead | `0100A5C00D162000` | 1.3.7 |  |
| Curious Expedition | `010079500E0DA000` | 1.0.4 |  |
| Curious Expedition 2 | `010033500E0DC000` | 3.3.2 |  |
| Cyberpunk 2077 | `0400DDB020648000` | v262144 |  |
| Cytus α | `010063100B2C2000` | 1.0.6 | handheld |
| Danganronpa 2: Goodbye Despair Anniversary Edition | `010083A014174000` | 1.0.1 |  |
| Danganronpa S: Ultimate Summer Camp | `0100DF3014170000` | 1.0.3 |  |
| Danganronpa V3: Killing Harmony Anniversary Edition | `010063F014176000` | 1.0.2 | 60 fps |
| Danganronpa: Trigger Happy Havoc Anniversary Edition | `0100812014172000` | 1.0.1 |  |
| DARK SOULS: REMASTERED | `01004AB00A260000` | 1.0.3 |  |
| Darkest Dungeon | `01008F1008DA6000` | 1.3.0 |  |
| Darkest Dungeon II | `0100E5E01C098000` | 1.1.0 | 60 fps |
| DAVE THE DIVER | `010097F018538000` | v1.0.6.1267 | 60 fps |
| Dead Cells | `0100646009FBE000` | 1.25.0 |  |
| Demon Slayer -Kimetsu no Yaiba- The Hinokami Chronicles 2 | `0100AD80208A8000` | 2.01 | 60 fps |
| Devil May Cry 3 Special Edition | `01007B600D5BC000` | 1.0.1 |  |
| Devil May Cry 5 | `0400CA902660C000` | 1.1.0 |  |
| Diablo II: Resurrected | `0100726014352000` | 1.0.34.0 |  |
| Diablo III: Eternal Collection | `01001B300B9BE000` | 2.7.7.92380 |  |
| Dicevaders | `01000C0029156000` | 1.0.1 | 60 fps |
| Digimon Story Cyber Sleuth: Complete Edition | `010014E00DB56000` | 1.0.3 |  |
| Digimon Story Time Stranger | `010062E01FE0C000` | 1.2.2 |  |
| Dispatch | `01008BA02525A000` | 1.0.19657 |  |
| Divinity: Original Sin 2 - Definitive Edition | `010027400CDC6000` | 1.0.12 | 60 fps |
| Donkey Kong Bananza | `040074A01BF12000` | v458752 |  |
| Donkey Kong Country Returns HD | `01009D901BC56000` | 1.1.0 |  |
| Donkey Kong Country: Tropical Freeze | `0100C1F0051B6000` | 1.0.2 |  |
| DOOM + DOOM II | `01008CB01E52E000` | 1.0.6 |  |
| DOOM 3 | `010029D00E740000` | 1.0.5 |  |
| DOOM: Eternal | `0100B1A00D8CE000` | 1.15 |  |
| DRAGON BALL FighterZ | `0100A250097F0000` | 01.50 |  |
| DRAGON BALL XENOVERSE 2 FOR NINTENDO SWITCH | `010078D000F88000` | 1.26.01 |  |
| DRAGON BALL Z: KAKAROT + A NEW POWER AWAKENS SET | `010051C0134F8000` | 1.70 | 60 fps |
| DRAGON BALL: Sparking! ZERO | `010035F022078000` | 2.0.76 | 60 fps |
| DRAGON QUEST BUILDERS 2 | `010042000A986000` | 1.7.3d |  |
| DRAGON QUEST I & II HD-2D Remake | `0100D7C01F254000` | 1.0.2 | 60 fps |
| DRAGON QUEST III HD-2D Remake | `01003E601E324000` | 1.1.2 | 60 fps |
| DRAGON QUEST MONSTERS: The Dark Prince | `0100A77018EA0000` | 1.0.6 | 60 fps |
| DRAGON QUEST MONSTERS: The Withered World | `01000F1021FB0000` | 1.0.1 | 60 fps |
| DRAGON QUEST VII Reimagined | `0100A9D01C446000` | 1.2.0 | 60 fps |
| DRAGON QUEST XI S: Echoes of an Elusive Age – Definitive Edition | `01006C300E9F0000` | 1.0.4 | 60 fps · 暂不支持 |
| DREDGE | `01008CD0172D6000` | 1.5.3 | 60 fps |
| Dungeons 4 - Nintendo Switch™ Edition | `0100F7901971C000` | v1.11 | 60 fps |
| Dungeons of Dreadrock - The Dead King's Secret | `0100DC601B96E000` | 1.07 |  |
| EA SPORTS FC 27 | `0100C49025D3E000` | 1.8d.310c | 60 fps |
| ELDEN RING Tarnished Edition | `0400F5802371E000` | 1.0.1 | 60 fps |
| ENDER LILIES: Quietus of the Knights | `0100CCF012E9A000` | 1.1.5c |  |
| ENDER MAGNOLIA: Bloom in the Mist | `0100EF901E552000` | 1.1.1 |  |
| ESP Ra.De. Ψ | `0100F9600E746000` | 1.4.1 |  |
| Factorio | `01004200189F4000` | 2.0.76 |  |
| Farming Simulator 26: Nintendo Switch Edition | `0100D440269E8000` | 1.0.1.0 |  |
| Fast Fusion | `040041E0212AE000` | v262144 |  |
| Fate/hollow ataraxia REMASTERED | `010070E022546000` | 1.0.2 b723 |  |
| Fate/stay night REMASTERED | `010023301E41C000` | 1.4.1 |  |
| FIFA 23 Legacy Edition | `01001C8016B4E000` | 1.0.3（也可 1.0.0） |  |
| FINAL FANTASY CRYSTAL CHRONICLES Remastered Edition | `0100CE4010AAC000` | 1.0.3 | 60 fps |
| FINAL FANTASY RESONANCE | `0100606026F12000` | 1.0.1 | 60 fps |
| FINAL FANTASY RESONANCE (Asian release) | `0100B8A026F14000` | 1.0.1 | 60 fps |
| FINAL FANTASY TACTICS - The Ivalice Chronicles | `010038B015560000` | 1.4.0 |  |
| FINAL FANTASY V | `0100AA201415C000` | 1.2.0_5 |  |
| FINAL FANTASY VI | `0100AA001415E000` | 1.2.1_5 |  |
| FINAL FANTASY VII | `0100A5B00BDC6000` | 1.0.3_5 |  |
| FINAL FANTASY VIII Remastered | `01008B900DC0A000` | 1.0.1_5 |  |
| FINAL FANTASY X/X-2 HD Remaster | `0100BC300CB48000` | 1.0.0 |  |
| FINAL FANTASY XII THE ZODIAC AGE | `0100EB100AB42000` | 1.1.0 |  |
| Fire Emblem Engage | `0100A6301214E000` | 2.0.0 | 60 fps |
| Fire Emblem Fortune's Weave | `04007EF01F8AE000` | v131072 | 60 fps |
| Fire Emblem: Three Houses | `010055D009F78000` | 1.2.0 |  |
| Fitness Boxing 2: Rhythm & Exercise | `0100073011382000` | 1.2.0 |  |
| Frostpunk | `0100B1C0249B4000` | 1.0.1 | 60 fps |
| Game Boy Advance – Nintendo Classics | `010012F017576000` | 3.2.0 |  |
| Game Boy – Nintendo Classics | `0100C62011050000` | 3.1.0 |  |
| Ghost Trick: Phantom Detective | `010029B018432000` | 1.0.0 |  |
| Grand Theft Auto III – The Definitive Edition | `0100C3C012718000` | 1.0.8 | 60 fps |
| Grand Theft Auto: San Andreas – The Definitive Edition | `010065A014024000` | 1.0.8 | 60 fps |
| Grand Theft Auto: Vice City – The Definitive Edition | `0100182014022000` | 1.0.8 | 60 fps |
| Graveyard Keeper | `0100B6800B5C8000` | 1.0.0.4633 | 60 fps |
| Graveyard Keeper 2 | `0100005027A18000` | 1.0.5 | 60 fps |
| Green Hell | `0100453012FEA000` | 1.0 | 60 fps |
| GRID Autosport | `0100DC800A602000` | 1.10.1_70328 |  |
| GRIME | `0100F300169B6000` | 1.3.9 | 60 fps |
| GRIME II | `010003402954C000` | 1.3.19000 | 60 fps |
| Guacamelee! 2 | `01007E100456C000` | 1.0.4 |  |
| Hades | `0100535012974000` | 1.0.38233 |  |
| Hades II | `0100A00019DE0000` | 0.0.126424（也可 1.0.141667） |  |
| Hand of Fate 2 | `01003620068EA000` | 1.0.5 |  |
| Hogwarts Legacy | `0100F7E00C70E000` | 1.0.5 | 60 fps |
| Hogwarts Legacy | `04009570209F8000` | v0 | 60 fps |
| Hollow Knight | `0100633007D48000` | 1.5.12620 | 60 fps |
| Hollow Knight: Silksong | `010013C00E930000` | 1.0.30000 | 60 fps |
| Hollow Knight: Silksong – Nintendo Switch 2 Edition | `040013C00E930000` | 1.0.30000 |  |
| Horizon Chase 2 | `0100001019F6E000` | 1.6.9 | 60 fps |
| Hyrule Warriors: Age of Calamity | `01002B00111A2000` | 1.3.0 | 60 fps |
| Hyrule Warriors: Age of Imprisonment | `04003F40232DE000` | v196608 |  |
| Hyrule Warriors: Definitive Edition | `0100AE00096EA000` | 1.0.1 |  |
| Iconoclasts | `0100BC60099FE000` | 1.15p |  |
| Immortals Fenyx Rising | `01004A600EC0A000` | 1.3.4 | 60 fps |
| INSIDE | `0100D2D009028000` | 1.0.3 | 60 fps |
| It Takes Two | `010092A0172E4000` | 1.0.3 | 60 fps |
| JoJo's Bizarre Adventure: All-Star Battle R | `010017A0128C4000` | 2.3.3 |  |
| JUMP FORCE Deluxe Edition | `0100183010F12000` | 1.08 | 60 fps |
| KINGDOM HEARTS - HD 1.5+2.5 ReMIX - | `010090C022978000` | 1.0.0 | 暂不支持（多程序合集） |
| Kirby Air Riders | `040077201BE50000` | 1.3.3 |  |
| Kirby and the Forgotten Land | `01004D300C5AE000` | 1.1.0 |  |
| Kirby and the Forgotten Land – Nintendo Switch 2 Edition + Star-Crossed World | `04004D300C5AE001` | 1.1.0 |  |
| Kirby Star Allies | `01007E3006DDA000` | 4.0.0a |  |
| Kirby's Dream Buffet | `0100A8E016236000` | 1.0.0a（也可 1.0.0） |  |
| Kunitsu-Gami: Path of the Goddess | `04000470212CE000` | 4.1.0 |  |
| L.A. Noire | `0100830004FB6000` | 1.2 | 60 fps |
| LEGO Harry Potter Collection | `010052A00B5D2000` | 1.0.1 |  |
| LEGO® CITY UNDERCOVER | `01003A30012C0000` | 1.0.2 | 60 fps |
| LEGO® MARVEL Super Heroes | `01006F600FFC8000` | 1.0.1 | 60 fps |
| LEGO® Star Wars™: The Skywalker Saga | `010042D00D900000` | 1.10.0 | 60 fps |
| LEGO® Voyagers | `01005B901F8EE000` | 1.1.0 |  |
| Library Of Ruina | `0100E7A019246000` | 1.03 |  |
| Little Nightmares | `01002FC00412C000` | 1.0.4 |  |
| Little Nightmares II | `010097100EDD6000` | 1.4 | 60 fps |
| Little Nightmares III | `010066101A55A000` | 1.2.2 | 60 fps |
| Love Is All Around 2 | `0100D2C024D06000` | 1.16.0.223 |  |
| Luigi's Mansion 3 | `0100DCA0064A6000` | 1.4.0 | 60 fps |
| Manual Samuel | `0100748009A28000` | 1.0.0 |  |
| Mario & Luigi: Brothership | `01006D0017F7A000` | 1.0.0 | 60 fps |
| Mario + Rabbids Kingdom Battle | `010067300059A000` | 1.9.589692 | 60 fps |
| Mario + Rabbids® Sparks of Hope | `0100317013770000` | 1.6.2225577 | 60 fps |
| Mario Golf: Super Rush | `0100C9C00E25C000` | 4.0.0 |  |
| Mario Kart 8 Deluxe | `0100152000022000` | 4.0.1（也可 4.0.0） |  |
| Mario Kart World | `0400C3F00006E000` | v0（也可 1.8.0） | 60 fps |
| Mario Party Superstars | `01006FE013472000` | 1.1.1 |  |
| Mario Strikers: Battle League | `010019401051C000` | 1.3.2 |  |
| Mario Tennis Fever | `0400D4201C6EA000` | v327680 |  |
| Mario vs. Donkey Kong | `0100B99019412000` | 1.0.1 |  |
| MARVEL Cosmic Invasion | `010059D020C26000` | 1.10 | 需抓一次 |
| Mega Man Legacy Collection | `01002D4007AE0000` | 1.0.3 |  |
| METAL GEAR SOLID: Peace Walker - Master Collection Version | `010099801C4FA000` | 1.3.0 | 暂不支持（多程序合集） |
| METAL GEAR SOLID: Peace Walker - Master Collection Version (Japan) | `0100C6F01C4F8000` | 1.3.0 | 暂不支持（多程序合集） |
| Metro 2033 Redux | `0100D4900E82C000` | 1.0.0 |  |
| Metroid Dread | `010093801237C000` | 2.1.0 |  |
| Metroid Prime 4: Beyond | `010019A01E2F2000` | 1.1.0 |  |
| Metroid Prime Remastered | `010012101468C000` | 1.0.0 |  |
| Minecraft Dungeons | `01006C100EC08000` | 1.17.0.0 | 60 fps |
| Minecraft Dungeons II | `0100A7C01B792000` | 1.1.3.0 | 60 fps |
| Minecraft for Nintendo Switch | `0100D71004694000` | 1.26.62 |  |
| Minecraft Legends | `01007C6012CC8000` | 1.18.19068.0 |  |
| Minecraft: Nintendo Switch Edition | `01006BD001E06000` | 1.0.17 |  |
| Mini Motorways | `01000D3015088000` | 1.22 |  |
| MIO: Memories in Orbit | `01000A001E978000` | 1.2.0.0 | 60 fps |
| MIYAMOTO | `0100A3E015E2C000` | 1.0.0 |  |
| Monster Boy and the Cursed Kingdom | `01006F7001D10000` | 1.0.5 |  |
| Monster Hunter Rise | `0100B04011742000` | 16.0.2 | 60 fps |
| Monster Train 2 | `010051701FB46000` | 1.1.1 |  |
| Monument Valley | `0100A0D02127E000` | 1.0.643 |  |
| Monument Valley 2 | `010078C021280000` | 1.0.385 |  |
| Monument Valley 3 | `0100EC70226F0000` | 1.5.20461 |  |
| Mortal Kombat 11 | `0100F2200C984000` | 1.0.26 |  |
| NARUTO SHIPPUDEN: ULTIMATE NINJA STORM 4 ROAD TO BORUTO | `01003F800CF5C000` | 1.1.0 |  |
| NARUTO SHIPPUDEN™: Ultimate Ninja® STORM 3 Full Burst | `01006BB00800A000` | 1.0.1 |  |
| NARUTO X BORUTO Ultimate Ninja STORM CONNECTIONS | `0100D2D0190A4000` | 1.7.1 |  |
| NBA 2K26 | `0100CBF022E18000` | 1.10 |  |
| Need For Speed™ Hot Pursuit Remastered | `010029B0118E8000` | 1.0.3 | 60 fps |
| NEEDY STREAMER OVERLOAD | `0100918018510000` | 1.4.0 |  |
| Ni no Kuni II: Revenant Kingdom PRINCE’S EDITION | `0100BE7013E06000` | 1.10 |  |
| NieR:Automata The End of YoRHa Edition | `010056B015FE8000` | 1.0.3 | 60 fps |
| NieR:Automata The End of YoRHa Edition | `0100B8E016F76000` | 1.0.3 | 60 fps |
| Night in the Woods | `0100921006A04000` | 1.0.2 |  |
| NINJA GAIDEN 3: Razor's Edge | `01002AF014F4C000` | 1.0.1 |  |
| NINJA GAIDEN Σ | `0100E2F014F46000` | 1.0.4 |  |
| NINJA GAIDEN Σ2 | `0100696014F4A000` | 1.0.2 |  |
| NINJA GAIDEN: Ragebound | `0100781020710000` | 1.0.7 |  |
| Nintendo 64 – Nintendo Classics | `0100C9A00ECE6000` | 4.2.0 |  |
| Nintendo Entertainment System – Nintendo Classics | `0100D870045B6000` | 9.1.0 |  |
| Nintendo Switch 2 Welcome Tour | `040057C02159A000` | ? |  |
| Nintendo Switch Sports | `0100D2F00D5C0000` | 1.5.0 | 60 fps |
| Nintendo Switch Sports Resort | `04008E001F098000` | ? |  |
| Oceanhorn | `01007D7001D0E000` | 1.0.1 |  |
| Oceanhorn 2: Knights of the Lost Realm | `01006CB010840000` | 1.1 | 60 fps |
| OCTOPATH TRAVELER | `010057D006492000` | 1.0.5 | 60 fps |
| OCTOPATH TRAVELER 0 | `01005270232F2000` | 1.0.5 | 60 fps |
| OCTOPATH TRAVELER II | `0100A3501946E000` | 1.1.1 | 60 fps |
| Opus Magnum: Complete Edition | `0100BE1025DA8000` | 1.4.1 |  |
| OPUS: The Day We Found Earth | `010049C0075F0000` | 3.1.0 |  |
| Orbitals | `040032B023CA4000` | 1.1.2.0 | 60 fps |
| Ori and the Blind Forest: Definitive Edition | `010061D00DB74000` | 1.0.2 |  |
| Ori and the Will of the Wisps | `01008DD013200000` | 1.2.1 |  |
| Outer Wilds | `01003DC0144B6000` | 1.1.15.1027 | 60 fps |
| Overcooked! 2 | `01006FD0080B2000` | 1.0.19 | 60 fps |
| Overcooked! All You Can Eat | `0100F28011892000` | 1.0.12 | 60 fps |
| Overcooked! Special Edition | `01009B900401E000` | 1.1.1 | 60 fps |
| Paper Mario: The Origami King | `0100A3900C3E2000` | 1.0.1 | 60 fps |
| Paper Mario: The Thousand-Year Door | `0100ECD018EBE000` | 1.0.1 | 60 fps |
| PARANORMASIGHT: The Mermaid's Curse | `0100FA801DB0A000` | 1.1.1 |  |
| PARANORMASIGHT: The Seven Mysteries of Honjo | `01006E5019C5A000` | 1.2 | 60 fps |
| Patrick's Parabox | `0100E44016C22000` | 1.0.1 |  |
| Pentiment | `010036F01AE9E000` | 1.3.2 |  |
| Persona 3 Portable | `0100DCD01525A000` | 1.0.2 |  |
| Persona 4 Golden | `010062B01525C000` | 1.0.2 |  |
| Persona 5 Royal | `01005CA01580E000` | 1.0.2 |  |
| Persona 5 Strikers | `0100801011C3E000` | 1.0.0 |  |
| Persona 5 Tactica | `010087701B092000` | 1.1.0 | 60 fps |
| Phoenix Wright: Ace Attorney Trilogy | `0100CB000A142000` | 1.1.0 |  |
| Pikmin 4 | `0100B7C00933A000` | 1.1.1 | 60 fps |
| Plants vs. Zombies: Replanted for Nintendo Switch™ | `01008C50239BE000` | 1.5.1 |  |
| Pokemon Pokopia | `0400A3A01EE4C000` | v655360 |  |
| POKKÉN TOURNAMENT DX | `0100B3F000BE2000` | 1.3.3 |  |
| Pokémon Brilliant Diamond | `0100000011D90000` | 1.3.0 | 60 fps |
| Pokémon FireRed Version | `0100554023408000` | 1.0.0 |  |
| Pokémon Friends | `010008C01E742000` | 1.1.5 |  |
| Pokémon LeafGreen Version | `010034D02340E000` | 1.0.0 |  |
| Pokémon Legends: Arceus | `01001F5010DFA000` | 1.1.1 |  |
| Pokémon Legends: Z-A | `0100F43008C44000` | 2.0.2 |  |
| Pokémon Scarlet | `0100A3D008C5C000` | 1.0.0 |  |
| Pokémon Shield | `01008DB008C2C000` | 1.3.2 | 60 fps |
| Pokémon Shining Pearl | `010018E011D92000` | 1.3.0 | 60 fps |
| Pokémon Sword | `0100ABF008968000` | 1.3.2 | 60 fps |
| Pokémon Violet | `01008F6008C5E000` | 1.0.0 |  |
| Pokémon: Let's Go, Eevee! | `0100187003A36000` | 1.0.2 |  |
| Pokémon: Let's Go, Pikachu! | `010003F003A34000` | 1.0.2 |  |
| Portal | `01007BB017812000` | 1.0.3 |  |
| Portal 2 | `0100ABD01785C000` | 1.0.3 |  |
| PRAGMATA | `0400C76024710000` | v196608 |  |
| Princess Peach: Showtime! | `01007A3009184000` | 1.0.0 | 60 fps |
| R-Type Tactics I • II Cosmos | `01003A8019D74000` | 1.0.11 |  |
| Raging Loop | `010020400E1C2000` | 1.0.0 |  |
| Rayman Legends: Definitive Edition | `01005FF002E2A000` | 1.2 |  |
| Re:ZERO -Starting Life in Another World- The Prophecy of the Throne | `01000B20117B8000` | 1.0.0 |  |
| Re:ZERO -Starting Life in Another World- The Prophecy of the Throne | `0100D800117F4000` | 1.0.2 |  |
| Red Dead Redemption | `01007820196A6000` | 1.0.7（也可 1.0.0 / 1.0.4） | 60 fps |
| Red Dead Redemption: Nintendo Switch 2 Edition | `040000B0196AA000` | v458752 |  |
| Resident Evil | `010050F00BC1A000` | 1.0.0 |  |
| Resident Evil 4 | `0400569027BF4000` | v131072 |  |
| Resident Evil 7 Biohazard Gold Edition | `0400101024F7A000` | ? |  |
| Return of the Obra Dinn | `010032E00E6E2000` | 1.0.1 |  |
| Rhythm Heaven Groove | `0100D9F01D474000` | 1.0.0 | handheld |
| Risk of Rain | `0100AAA00ACBE000` | 1.0.3 |  |
| Risk of Rain 2 | `010076D00E4BA000` | 1.4.1 |  |
| Risk of Rain Returns | `0100D1801A0F4000` | 1.0.5 |  |
| RIVE: Ultimate Edition | `010069C00401A000` | 1.22 |  |
| ROMANCE OF THE THREE KINGDOMS 8 REMAKE | `0100C2A01A730000` | 1.1.3 |  |
| ROMANCE OF THE THREE KINGDOMS XIV with Power-Up Kit (Asia) | `0100CD4012DCA000` | 1.1.1 |  |
| ROMANCE OF THE THREE KINGDOMS XIV: Diplomacy and Strategy Expansion Pack | `0100ED7012DB2000` | 1.0.10 |  |
| Romancing SaGa 2: Revenge of the Seven | `010045301B86C000` | 1.1.0 | 60 fps |
| Romancing SaGa 3 | `0100D0400D27A000` | 1.0.2 | 60 fps |
| Rune Factory 3 Special | `0100E000191B4000` | 1.0.4 |  |
| Rune Factory: Guardians of Azuma | `01003AF0200B0000` | 1.1.4 | 60 fps |
| Réussir : Code de la route | `0100EA300DE6E000` | 1.0.1 |  |
| Sam & Max: The Devil's Playhouse | `0100D5501857E000` | 1.8.0 |  |
| SANABI | `01000AA018F24000` | 1.0.11 |  |
| Sayonara Wild Hearts | `010010A00A95E000` | 1.3.3 |  |
| SD GUNDAM G GENERATION CROSS RAYS | `010055700CEA8000` | 1.6.3 |  |
| Sea of Stars | `01008C0016544000` | 2.0.59001 |  |
| SEGA Genesis – Nintendo Switch Online | `0100B3C014BDA000` | 3.1.1 |  |
| Sega Mega Drive Classics | `0100F7300B24E000` | 1.0.2 |  |
| Shadowrun Returns | `0100371013B3E000` | 1.3.0 | 60 fps |
| Shadowrun: Dragonfall - Director's Cut | `01008310154C4000` | 1.3.0 | 60 fps |
| Shadowrun: Hong Kong - Extended Edition | `0100C610154CA000` | 1.3.0 | 60 fps |
| Shantae | `0100430013120000` | 1.0.1 |  |
| Shantae Advance: Risky Revolution | `010031101D400000` | 1.0.925387 |  |
| Shantae: Half-Genie Hero | `0100AE0003424000` | 1.05 |  |
| Shantae: Risky's Revenge - Director's Cut | `0100ADA012370000` | 1.01 |  |
| Shin chan: Shiro and the Coal Town | `010049901D704000` | 1.0.2 |  |
| SHIN MEGAMI TENSEI V: Vengeance | `010069C01AB82000` | 1.0.3 | 60 fps |
| SHINOBI: Art of Vengeance | `010046701B488000` | 1.21 |  |
| Shovel Knight Dig | `0100B62017E68000` | 2.0.3 |  |
| Shovel Knight: Treasure Trove | `010057D0021E8000` | 4.2 |  |
| Sid Meier's Civilization VI | `010044500C182000` | 1.2.19 |  |
| Sid Meier's Civilization VII | `0100C3601518C000` | 1.5.0.1 |  |
| Sifu | `01007B5017A12000` | 0.1 | 60 fps |
| Silver Pines | `0100D5B026844000` | 1.0.0 |  |
| Slay the Spire | `010026300BA4A000` | 1.0 |  |
| SnowRunner | `0100FBD013AB6000` | 1.0.42 | 60 fps |
| SONIC FORCES | `0100111004460000` | 1.1.0 |  |
| SONIC FORCES | `01001270012B6000` | 1.1.0 |  |
| Sonic Frontiers | `01004AD014BF0000` | 1.4.1 | 60 fps |
| Sonic Frontiers Definitive Edition | `0400921025B32000` | 1.0.0 |  |
| Sonic Racing: CrossWorlds | `01006E001823C000` | 1.41 |  |
| Sonic Superstars | `01008F701C074000` | 1.1.8 |  |
| SONIC X SHADOW GENERATIONS | `01005EA01C0FC000` | 1.10 | 60 fps · 暂不支持（多程序合集） |
| South Park: The Fractured But Whole | `01008F2005154000` | 1.05 | 60 fps |
| South Park: The Stick of Truth | `010095300B6A4000` | 1.01 |  |
| Spelunky 2 | `01007EC013ABC000` | 1.28.0 |  |
| Splatoon 2 | `01003BC0000A0000` | 5.5.2 |  |
| Splatoon 3 | `0100C2500FC20000` | 12.0.0 |  |
| Splatoon Raiders | `0400380020056000` | v65536 |  |
| SpongeBob SquarePants: Titans of the Tide | `0100A0902789A000` | 1.4.0 |  |
| Star Fox | `0400E88025B1A000` | v131072 |  |
| STAR OCEAN First Departure R | `0100EBF00E702000` | 1.0.0 |  |
| Star Ocean: The Second Story R | `010065301A2E0000` | 1.1.0 | 60 fps |
| STAR WARS™: Battlefront Classic Collection | `010040701B948000` | 1.0.4 | handheld |
| Stardew Valley | `0100E65002BB8000` | 1.6.15.13 |  |
| Starlink: Battle for Atlas | `01002CC003FE6000` | 1.0.6 | 60 fps |
| StarVaders | `0100F57028F40000` | 1.0.3 | 60 fps |
| SteamWorld Dig | `01009320084A4000` | 1.12.0 |  |
| SteamWorld Dig 2 | `0100CA9002322000` | 4.1.1 |  |
| SteamWorld Heist II | `010089C01E9CA000` | 1.5.1 |  |
| SteamWorld Heist: Ultimate Edition | `010016100A186000` | 2.2.1 |  |
| STEINS;GATE RE:BOOT | `01008BC024FDE000` | 1.0.3 |  |
| stitch. | `010025801CEA8000` | 1.2 | 60 fps · handheld |
| STORY OF SEASONS: Friends of Mineral Town | `0100ED400EEC2000` | 1.0.5 |  |
| STORY OF SEASONS: Grand Bazaar | `0100DAE01E4C8000` | 1.5.0 | 60 fps |
| Stray | `010075101EF84000` | 1.6.0 | 60 fps |
| Streets of Rage 4 | `0100EC9010258000` | 1.0.9 |  |
| Subnautica | `0100429011144000` | 1.23.83358 | 60 fps |
| Subnautica: Below Zero | `010014C011146000` | 1.23.55063 | 60 fps |
| SUPER BOMBERMAN R 2 | `0100B87017D94000` | 1.3.1 |  |
| Super Mario 3D All-Stars | `010049900F546000` | 1.1.4 | 暂不支持（多程序合集） |
| Super Mario 3D World + Bowser's Fury | `010028600EBDA000` | 1.2.2 |  |
| Super Mario Bros. 35 | `0100277011F1A000` | 1.0.2 |  |
| Super Mario Bros. Wonder | `010015100B514000` | 1.2.1（也可 1.0.0 / 1.0.1） |  |
| Super Mario Bros. Wonder – Nintendo Switch 2 Edition + Meetup in Bellabel Park | `040015100B514001` | 1.2.1 |  |
| Super Mario Galaxy | `010099C022B96000` | 1.3.1 | handheld · 需抓一次 |
| Super Mario Galaxy 2 | `0100FD8022DAA000` | 1.4.0 | handheld · 需抓一次 |
| Super Mario Odyssey | `0100000000010000` | 1.4.1 |  |
| Super Mario Party | `010036B0034E4000` | 1.1.0 |  |
| Super Mario Party Jamboree | `0100965017338000` | 2.3.0 |  |
| Super Mario RPG | `0100BC0018138000` | 1.0.1 |  |
| Super Monkey Ball Banana Mania | `010001701248C000` | 1.0.4 |  |
| Super Monkey Ball Banana Rumble | `010031F019294000` | 2.20 |  |
| Super Nintendo Entertainment System – Nintendo Classics | `01008D300C50C000` | 6.0.0 |  |
| SUPER ROBOT WARS Y | `010063301BD50000` | 1.4.1 |  |
| Super Smash Bros. Ultimate | `01006A800016E000` | 13.0.5 |  |
| Tactics Ogre: Reborn | `0100E12013C1A000` | 1.0.6 |  |
| Taiko Risshiden V DX | `0100346017304000` | 1.1.1 | handheld |
| Tales of Eternia Remastered | `010006E0230AC000` | 2.1.0（也可 2.0.0） |  |
| Team Sonic Racing | `010092B0091D0000` | 1.0.3 | 60 fps |
| Teenage Mutant Ninja Turtles: Shredder's Revenge | `0100FE701475A000` | 1.0.9 |  |
| Teenage Mutant Ninja Turtles: Splintered Fate | `01005CF01E784000` | 2.1.1 |  |
| Tetris® Effect: Connected | `0100DE501433A000` | 1.0.0 |  |
| Tetris® Forever | `0100FAA020246000` | 1.0.7 |  |
| The Binding of Isaac: Rebirth | `01009BC00C38A000` | 1.0 |  |
| The Elder Scrolls V: Skyrim | `01000A10041EA000` | 1.1.404.0 | 60 fps |
| The Elder Scrolls V: Skyrim Anniversary Edition | `04008C6024BB4000` | 1.7.86.0 |  |
| The Game Of Life 2 | `0100B620139D8000` | 1.0.2 |  |
| the Game Of Life for Nintendo Switch | `010012B020FDA000` | 1.1.1 | 60 fps |
| The Great Ace Attorney Chronicles | `010036E00FB20000` | 1.0.0 |  |
| The Legend of Heroes: Trails from Zero | `01001920156C2000` | 1.5.8 | 需抓一次 |
| The Legend of Heroes: Trails into Reverie | `01008CB0156BC000` | 1.0.4 |  |
| The Legend of Zelda: Breath of the Wild | `01007EF00011E000` | 1.9.0 | 60 fps |
| The Legend of Zelda: Echoes of Wisdom | `01008CF01BAAC000` | 1.1.0 |  |
| The Legend of Zelda: Link's Awakening | `01006BB00C6F0000` | 1.1.0 |  |
| The Legend of Zelda: Ocarina of Time | `0400486024DEC000` | 1.1.1 | 60 fps |
| The Legend of Zelda: Skyward Sword HD | `01002DA013484000` | 1.0.1 |  |
| The Legend of Zelda: Tears of the Kingdom | `0100F2C0115B6000` | 1.4.3 | 60 fps |
| The Legend of Zelda: Tears of the Kingdom – Nintendo Switch 2 Edition | `0400F2C0115B6001` | 1.4.3 |  |
| The Rogue Prince of Persia | `01008D9022462000` | 1.1.0 | 60 fps |
| The Sokoban | `01003B4015BE4000` | 1.0.0 |  |
| The Talos Principle | `010092A00D43C000` | 1.0.2 | 需抓一次 |
| The Witcher 3: Wild Hunt | `0100E67012924000` | 4.04b | 60 fps |
| The Witcher 3: Wild Hunt — Complete Edition | `0100A0800E9C4000` | 4.04b | 60 fps |
| The Witcher 3: Wild Hunt — Nintendo Switch 2 Edition | `040012F028BC2000` | 5.01 |  |
| The Wolf Among Us Remastered | `0100E000276F6000` | 1.0.1 |  |
| The World Ends with You -Final Remix- | `0100C1500B82E000` | 1.0.0 | handheld |
| Thronebreaker: The Witcher Tales | `0100E910103B4000` | 1.0.2 | 60 fps |
| Ticket To Ride | `010081D01E246000` | 1.10.0 |  |
| Tomb Raider I-III Remastered Starring Lara Croft | `010024601BB16000` | 1.1.4 |  |
| Tomb Raider: Definitive Edition | `0100092021C80000` | 1.0.4 | 60 fps |
| Tomodachi Life: Living the Dream | `010051F0207B2000` | 1.0.2 | 60 fps |
| Tony Hawk's™ Pro Skater™ 3 + 4 | `01000AD01F94A000` | 1.07 | 60 fps |
| Tony Hawk’s™ Pro Skater™ 1 + 2 | `0100CC00102B4000` | 1.0.3 | 60 fps |
| Trails in the Sky 1st Chapter | `01002C9022770000` | 1.0.6 |  |
| Trails in the Sky 1st Chapter (Asia) | `01001E9023920000` | 1.0.6.1 |  |
| Trails in the Sky 2nd Chapter | `01007A2027548000` | 1.0.4 |  |
| TRIANGLE STRATEGY | `0100CC80140F8000` | 1.1.1 | 60 fps |
| TSUKIHIME A piece of blue glass moon | `010057A01E4D4000` | 1.0.2 |  |
| TUNIC | `0100DA801624E000` | 1.0.3 | 60 fps |
| Twelve Minutes | `0100CD701434C000` | 1.0.1 |  |
| Two Point Campus | `0100D4A012FF2000` | 10.2.144623 | 60 fps |
| Two Point Hospital | `010031200E044000` | 1.0.14 | 60 fps |
| ULTRA STREET FIGHTER II: The Final Challengers | `01007330027EE000` | 1.1.1 |  |
| Uncharted Waters IV with Power-Up Kit HD Version | `0100F0E0136BE000` | 1.0.2 |  |
| Unicorn Overlord | `010069401ADB8000` | 1.05 |  |
| Unicorn Overlord (Asia) | `010054B01AD92000` | 1.05 |  |
| UnMetal | `01008F4014A74000` | 1.2.0 |  |
| Unrailed! | `010042C011476000` | 1.0.12 |  |
| Untitled Goose Game | `010082400BCC6000` | 1.1.2 |  |
| Valkyria Chronicles 4 | `01005C600AC68000` | 1.0.0 | 60 fps |
| Vampire Crawlers | `010040502453E000` | v1.5.1 |  |
| Vampire Survivors | `010089A0197E4000` | 1.14.111 |  |
| Voice of Cards: The Beasts of Burden | `010022D016030000` | 1.0.1 |  |
| Voice of Cards: The Forsaken Maiden | `0100C39012E2A000` | 1.0.3 |  |
| Voice of Cards: The Isle Dragon Roars | `010071400F836000` | 1.0.3 |  |
| Volcano Princess | `01007CB025C58000` | 1.0.2 |  |
| Wargroove | `01000F0002BB6000` | 2.1.7 |  |
| Wargroove 2 | `0100AD401A2F0000` | 1.2.12 |  |
| Warhammer Survivors | `0100CAA026246000` | 1.0.0 |  |
| WarioWare: Get It Together! | `0100563010E0C000` | 1.0.0 |  |
| WarioWare: Move It! | `010045B018EC2000` | 1.0.0 |  |
| Well Dweller | `0100217023F6C000` | 1.0.0 |  |
| What Remains of Edith Finch | `010038900DFE0000` | 1.0.0 | 60 fps |
| Wingspan | `0100E05011350000` | 1.7.723 |  |
| WITCH ON THE HOLY NIGHT | `0100751018DBA000` | 1.0.3 |  |
| Wolfenstein II: The New Colossus | `01009040091E0000` | 1.2 |  |
| WRC Generations - The FIA WRC Official Game | `0100041018810000` | 1.2.2 |  |
| XCOM 2 Collection | `0100D0B00FB74000` | 1.0.3 | 暂不支持（多程序合集） |
| Xenoblade Chronicles 2 | `0100E95004038000` | 2.1.0 | 60 fps |
| Xenoblade Chronicles 2 – Nintendo Switch 2 Edition | `0400E95004038001` | 3.0.1 |  |
| Xenoblade Chronicles 2: Torna - The Golden Country | `0100C9F009F7A000` | 2.0.1 | 60 fps |
| Xenoblade Chronicles 3 | `010074F013262000` | 2.2.1 | 60 fps |
| Xenoblade Chronicles 3 – Nintendo Switch 2 Edition | `040074F013262001` | 3.0.0 |  |
| Xenoblade Chronicles X: Definitive Edition | `0100453019AA8000` | 1.0.1 | 60 fps |
| Xenoblade Chronicles X: Definitive Edition – Nintendo Switch 2 Edition | `0400453019AA8001` | 2.0.0 |  |
| Xenoblade Chronicles: Definitive Edition | `0100FF500E34A000` | 1.1.2 | 60 fps |
| Xenoblade Chronicles: Definitive Edition – Nintendo Switch 2 Edition | `0400FF500E34A001` | 2.0.0 |  |
| Yakuza Kiwami | `0100C9801FEE6000` | 1.01 |  |
| Yo-kai Gakuen Y: Waiwai Gakuen Seikatsu | `010051D010FC2000` | 4.0.0 | 60 fps |
| Yo-kai Watch 4 PuraPura | `010086C00AF7C000` | 2.2.0 | 60 fps |
| Yoku's Island Express | `010002D00632E000` | 1.0.2 |  |
| Yoshi and the Mysterious Book | `0400245021D2C000` | 1.0.2 |  |
| Yoshi's Crafted World | `01006000040C2000` | 1.0.1 |  |
| ŌKAMI HD | `0100276009872000` | 1.0.0 |  |
