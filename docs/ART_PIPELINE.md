# ART_PIPELINE — 視覺風格與 Google Gemini 產圖規範

本專案的美術圖片規劃透過**外部 Google Gemini** 生成後再匯入 Godot，以節省 Antigravity 的 token 與流量。  
**開始批次產圖前，請務必統一以下規格**，否則 2.5D 等角圖塊在 Godot 內將無法對齊。

---

## 1. 雙場景視覺反差規範 **[已確認]**

| 場景 | 風格定位 | 關鍵特徵 |
| :--- | :--- | :--- |
| **魔塔／隨機秘境** | **適度沉穩奇幻 RPG 風** | 略帶神秘與層次的石造地城氛圍，**避免過度暗黑、血腥或寫實壓抑**；怪物與元素效果（木／水／火／土）保持高對比、手機一眼就能辨認。 |
| **家園／村莊** | **日系清爽賽璐璐 ＋ 溫和奇幻色彩（3 + 4 融合）** | 乾淨俐落的深棕／暖灰描邊、柔和賽璐璐陰影、明亮溫暖的草木與燈光，與塔內形成「回到安全家園」的鮮明情緒反差。 |
| **共用 UI** | 深木色＋柔和金屬框（或溫潤羊皮紙風） | 確保在塔內沉穩背景與家園明亮背景上都有高可讀性；字體需支援繁體中文（如 Noto Sans TC）。 |

---

## 2. 2.5D 等角視角（Isometric）技術規格 **[暫定建議值]**

| 項目 | 建議規格 | 說明 |
| :--- | :--- | :--- |
| **投影角度** | **2:1 等角菱形（Dimetric / Isometric）** | 對應 Godot 4 `TileMapLayer` 的 `TILE_SHAPE_ISOMETRIC`（寬:高 = `2:1`）。 |
| **邏輯地塊尺寸** | `256 × 128 px`（或高解析素材縮至 `128 × 64 px`） | 地面菱形磚的寬度為高度的 2 倍。 |
| **單格物件畫布** | `256 × 256 px`（高建物可用 `256 × 384 px` / `512 × 512 px`） | `2×2` 建築寬度對齊兩個等角菱形跨距。 |
| **檔案格式** | **PNG（透明背景 RGBA）** | Gemini 若產生純色背景（如純綠 `#00FF00` 或純白），匯入前先統一去背裁切。 |
| **錨點規則** | **物件底座中心（Bottom-Center Footprint）** | 下緣留白固定（例如 `16 px`），方便 Godot `y_sort` 精準排序不浮空。 |
| **光影方向** | **統一由「左上方」照射** | 確保不同時間生成的素材擺在同一張地圖時不會光影打架。 |
| **命名規範** | 小寫英文＋底線：`{類別}_{名稱}_{變體}.png` | 例：`homeland_forge_lv1.png`、`env_crystal_fire.png`、`enemy_slime_fire.png`。 |

---

## 3. Google Gemini 產圖提示詞範本（可直接複製使用）

> **小技巧**：建議先在同一段 Gemini 對話中產出 1 張「風格基準圖」並滿意後，後續所有素材都貼上**同一段「共用規格詞」＋引用基準圖**，風格一致性會高非常多！

### 3.1 家園／村莊物件（3+4 溫和賽璐璐奇幻風）
```text
Create a single 2D game asset sprite for a mobile strategy RPG.
View: 2.5D isometric view with a strict 2:1 dimetric diamond ground footprint, facing bottom-right/front evenly.
Style: Crisp Japanese anime cel-shaded lineart blended with warm cozy fantasy RPG colors (NOT dark, NOT gritty, NOT photorealistic). Clean dark-brown outlines, soft warm daylight coming from the top-left.
Subject: [在此填入物件，例如：a cozy blacksmith forge cottage with stone chimney, glowing orange anvil, wooden awning, small barrel].
Composition: Centered object filling ~75% of the frame, complete object with nothing cropped, grounded flat on its isometric base.
Background: Solid pure flat magenta (#FF00FF) or plain white background for easy cutout, NO drop shadow cast far outside the base, NO text, NO UI, NO border, NO extra floating icons.
```

### 3.2 家園環境屬性設施（用來連動秘境！）
```text
Create a single 2D game asset sprite for an isometric fantasy town builder.
View: 2.5D isometric view, strict 2:1 diamond base footprint (1x1 tile).
Style: Crisp anime cel-shaded lineart with warm fantasy RPG palette, clean dark-brown outlines, light from top-left.
Subject: [在此填入屬性景觀，例如：a glowing fire elemental crystal cluster on a small carved stone pedestal / a serene blue water spirit fountain pond / a lush glowing emerald nature tree].
Composition: Centered, full silhouette uncropped, vibrant readable elemental color.
Background: Plain solid flat white background (#FFFFFF) for easy background removal, NO text, NO UI, NO ground tile extending beyond its small footprint.
```

### 3.3 魔塔／秘境怪物（適度沉穩奇幻 RPG 風）
```text
Create a single 2D game character sprite for a fantasy dungeon RPG.
View: 2.5D isometric three-quarter view, facing slightly toward bottom-left or bottom-right.
Style: Semi-stylized fantasy RPG illustration with moderate moody shading and crisp silhouettes (NOT overly dark, NOT gory, NOT hyper-realistic). High readability on a mobile screen. Light from top-left.
Subject: [在此填入怪物，例如：a fire-elemental slime creature with glowing amber core / an ice crystal golem with clear blue facets].
Composition: Centered full-body character, clear pose, strong elemental color identity.
Background: Solid flat plain white background (#FFFFFF) for easy cutout, NO text, NO UI, NO health bars, NO dungeon background scenery.
```

### 3.4 UI 圖示（技能／材料／道具／建築按鈕）
```text
Create a single 2D game icon asset.
Style: Clean stylized fantasy RPG icon, crisp dark outlines, vibrant readable colors, subtle glossy highlight, matching a warm wooden-and-gold mobile UI.
Subject: [在此填入圖示，例如：a blazing crimson fire crystal shard material icon].
Composition: Centered single object inside a square frame with comfortable padding.
Background: Solid flat plain white background (#FFFFFF) for easy cutout, NO frame border, NO text, NO numbers.
```

---

## 4. 去背與匯入 Godot 檢查清單

1. **去背與邊緣清理**：用去背工具移除純色背景，檢查是否有白邊／紫邊殘留（可使用工具縮邊 1 px 或羽化移除）。
2. **裁切與統一畫布**：將同一類別素材置中放入統一尺寸畫布（如 `256×256`），確認底部接觸點位於同一水平線。
3. **檔案命名**：改為英文 `snake_case`，放入 `assets/` 對應子資料夾。
4. **先用佔位圖（Placeholder）跑通流程**：開發早期可先用簡單色塊菱形／文字標籤驗證遊戲性，**確認比例與格子數後再大量用 Gemini 產正式圖**，避免重工。

---

## 5. MVP 最小美術資產清單（建議第一批產出）

- **地面磚塊（3 張）**：家園草地磚、家園石板路磚、魔塔石地磚。
- **牆壁與互動（4 張）**：魔塔石牆、上鎖金門、寶箱、樓梯／傳送門。
- **角色與怪物（5 張）**：主角 1、木屬性怪 1、水屬性怪 1、火屬性怪 1、土屬性怪 1。
- **家園建築（4 張）**：鐵匠鋪、煉金屋、商店攤位、天賦石碑。
- **家園環境設施（4 張）**：靈樹（木）、水泉／冰晶（水）、火水晶（火）、岩柱／土晶簇（土）。
- **核心圖示（9 張）**：HP、MP、金幣、木頭、石頭、木／水／火／土材料碎片。

*(合計約 29 張即可讓 MVP 視覺非常完整！等核心試玩確認後再擴充更多怪物、多等級建築與光／暗等未來屬性。)*

---

## 6. MVP 29 張 Google Gemini 即用提示詞清單（可分批貼上）

> **使用方式**：
> 1. 建議**依下方 6 批**貼進 Google Gemini（每次 1 批，避免同時生太多張導致畫風飄移）。
> 2. 生圖後下載成 PNG，用去背工具移除純白（`#FFFFFF`）或純品紅（`#FF00FF`）背景，按表列檔名放入專案對應的 `assets/` 子資料夾。
> 3. **家園／環境／磚塊**採 `3+4` 日系清爽賽璐璐＋溫和奇幻風；**魔塔牆壁／怪物**採適度沉穩奇幻 RPG 風（避免過度暗黑或寫實）。

### 第 1 批：地面磚塊（3 張 → `assets/tiles/`，建議 `256 × 128 px`）

- `tile_homeland_grass.png`
  ```text
  Create a single 2D isometric ground tile sprite (strict 2:1 dimetric diamond shape, thin bevelled dirt edge underneath). Crisp Japanese anime cel-shaded lineart with warm cozy fantasy RPG colors, light from top-left. Subject: lush warm sunlit grass meadow tile with tiny subtle tufts and two tiny clover leaves, seamless repeatable look. Pure flat solid white background (#FFFFFF), centered, nothing cropped, no text, no UI, no grid overlay.
  ```
- `tile_homeland_path.png`
  ```text
  Create a single 2D isometric ground tile sprite (strict 2:1 dimetric diamond shape, thin earth rim underneath). Crisp Japanese anime cel-shaded lineart with warm cozy fantasy RPG colors, light from top-left. Subject: charming fantasy village cobblestone walkway tile with rounded warm beige and sand-grey paving stones and tiny grass edges. Pure flat solid white background (#FFFFFF), centered, nothing cropped, no text, no UI.
  ```
- `tile_tower_stone.png`
  ```text
  Create a single 2D isometric ground tile sprite (strict 2:1 dimetric diamond shape, thin stone slab edge underneath). Semi-stylized fantasy RPG illustration with moderate moody shading (NOT overly dark, NOT photorealistic), light from top-left. Subject: ancient dungeon flagstone floor tile in cool slate grey with subtle carved grooves and mild wear. Pure flat solid white background (#FFFFFF), centered, nothing cropped, no text, no UI.
  ```

### 第 2 批：牆壁與互動物件（4 張 → `assets/tower/`，建議 `256 × 256 px`）

- `tower_wall_stone.png`
  ```text
  Create a single 2D isometric dungeon wall block sprite (strict 2:1 diamond footprint, tall vertical stone block). Semi-stylized fantasy RPG illustration with moderate moody shading (NOT overly dark, NOT gritty), light from top-left. Subject: sturdy carved medieval stone dungeon wall block with layered slate bricks and subtle moss edge near the base. Grounded flat, bottom-center aligned, pure flat solid white background (#FFFFFF), no drop shadow outside base, no text, no UI.
  ```
- `tower_door_gold.png`
  ```text
  Create a single 2D isometric locked dungeon gate sprite (strict 2:1 diamond base footprint, aligned to isometric wall angle). Semi-stylized fantasy RPG illustration with moderate moody shading, crisp silhouette, high mobile readability, light from top-left. Subject: ornate locked golden-bronze metal dungeon door framed in stone with a glowing keyhole emblem in the center. Pure flat solid white background (#FFFFFF), centered, nothing cropped, no text, no UI.
  ```
- `tower_chest_closed.png`
  ```text
  Create a single 2D isometric treasure chest sprite (strict 2:1 diamond ground orientation, bottom-center footprint). Semi-stylized fantasy RPG illustration with moderate moody shading and warm golden highlights, light from top-left. Subject: classic closed fantasy wooden treasure chest reinforced with polished brass bands and a glowing lock clasp. Pure flat solid white background (#FFFFFF), centered, nothing cropped, no text, no UI.
  ```
- `tower_stairs_up.png`
  ```text
  Create a single 2D isometric dungeon portal / staircase sprite (strict 2:1 diamond base footprint). Semi-stylized fantasy RPG illustration with moderate moody shading and bright readable magic glow, light from top-left. Subject: carved stone spiral staircase ascending into a warm glowing cyan-gold magic doorway arch leading to the next floor. Pure flat solid white background (#FFFFFF), centered, nothing cropped, no text, no UI.
  ```

### 第 3 批：角色與四元素怪物（5 張 → `assets/characters/`，建議 `256 × 256 px`）

- `char_hero.png`
  ```text
  Create a single 2D game character sprite for a mobile strategy RPG. View: 2.5D isometric three-quarter view facing bottom-right. Style: crisp Japanese anime cel-shaded lineart blended with warm fantasy RPG colors, high readability on mobile, light from top-left. Subject: a brave young adventurer knight wearing light blue-and-cream tunic, leather shoulder pads, small brown cape, holding a gleaming steel short sword and round wooden buckler. Full-body standing idle pose, centered, pure flat solid white background (#FFFFFF), no cast shadow outside feet, no text, no UI.
  ```
- `enemy_treant_wood.png`
  ```text
  Create a single 2D game monster sprite for a fantasy dungeon RPG. View: 2.5D isometric three-quarter view facing bottom-left. Style: semi-stylized fantasy RPG illustration with moderate moody shading and crisp silhouette (NOT overly dark, NOT gory), high mobile readability, light from top-left. Subject: a sturdy wood-elemental treant monster made of twisted dark-oak bark, glowing emerald leaf crown, and mossy vine arms. Full-body centered pose, pure flat solid white background (#FFFFFF), no text, no UI, no health bar.
  ```
- `enemy_slime_water.png`
  ```text
  Create a single 2D game monster sprite for a fantasy dungeon RPG. View: 2.5D isometric three-quarter view facing bottom-left. Style: semi-stylized fantasy RPG illustration with moderate moody shading and crisp translucent highlights, high mobile readability, light from top-left. Subject: a glossy sapphire-blue water-elemental slime creature with swirling aqua currents and a bright icy crystal core inside. Full-body centered pose, pure flat solid white background (#FFFFFF), no text, no UI, no health bar.
  ```
- `enemy_imp_fire.png`
  ```text
  Create a single 2D game monster sprite for a fantasy dungeon RPG. View: 2.5D isometric three-quarter view facing bottom-left. Style: semi-stylized fantasy RPG illustration with moderate moody shading and crisp silhouette (NOT overly dark, NOT gory), high mobile readability, light from top-left. Subject: a mischievous fire-elemental ember imp with charcoal-crimson skin, glowing amber horns, floating flame mane, and small fiery tail. Full-body centered pose, pure flat solid white background (#FFFFFF), no text, no UI, no health bar.
  ```
- `enemy_golem_earth.png`
  ```text
  Create a single 2D game monster sprite for a fantasy dungeon RPG. View: 2.5D isometric three-quarter view facing bottom-left. Style: semi-stylized fantasy RPG illustration with moderate moody shading and crisp silhouette, high mobile readability, light from top-left. Subject: a compact heavy earth-elemental sandstone golem with carved ochre stone blocks, floating pebble shoulders, and warm amber rune cracks glowing along its chest. Full-body centered pose, pure flat solid white background (#FFFFFF), no text, no UI, no health bar.
  ```

### 第 4 批：家園功能建築（4 張 → `assets/homeland/`，建議 `512 × 512 px`、`2×2` 底座）

- `homeland_forge_lv1.png`
  ```text
  Create a single 2D isometric game building sprite for a mobile town builder RPG. View: strict 2:1 dimetric diamond ground footprint (2x2 tiles). Style: crisp Japanese anime cel-shaded lineart blended with warm cozy fantasy RPG colors (NOT dark, NOT gritty, NOT photorealistic), clean dark-brown outlines, soft warm daylight from top-left. Subject: a cozy medieval blacksmith forge cottage with stone chimney, open wooden awning, glowing orange hearth furnace, anvil, weapon rack, and small barrel. Centered, filling ~75% of frame, grounded flat, pure flat solid white background (#FFFFFF), no far drop shadow, no text, no UI.
  ```
- `homeland_alchemy_lv1.png`
  ```text
  Create a single 2D isometric game building sprite for a mobile town builder RPG. View: strict 2:1 dimetric diamond ground footprint (2x2 tiles). Style: crisp Japanese anime cel-shaded lineart blended with warm cozy fantasy RPG colors, clean dark-brown outlines, warm daylight from top-left. Subject: a whimsical cozy alchemy lab & herbalist cottage with curved tiled roof in soft teal-purple, round glass window, outdoor herb drying rack, small bubbling potion cauldron, and wooden crate of bottles. Centered, nothing cropped, pure flat solid white background (#FFFFFF), no text, no UI.
  ```
- `homeland_shop_lv1.png`
  ```text
  Create a single 2D isometric game building sprite for a mobile town builder RPG. View: strict 2:1 dimetric diamond ground footprint (2x2 tiles). Style: crisp Japanese anime cel-shaded lineart blended with warm cozy fantasy RPG colors, clean dark-brown outlines, warm daylight from top-left. Subject: a lively fantasy village merchant stall / general shop with striped cream-and-terracotta fabric awning, wooden display counter, hanging lantern, sacks of goods, and gold coin pouch sign (no readable letters). Centered, nothing cropped, pure flat solid white background (#FFFFFF), no text, no UI.
  ```
- `homeland_talent_monument.png`
  ```text
  Create a single 2D isometric game building sprite for a mobile town builder RPG. View: strict 2:1 dimetric diamond ground footprint (2x2 tiles). Style: crisp Japanese anime cel-shaded lineart blended with warm cozy fantasy RPG colors, clean dark-brown outlines, warm daylight from top-left. Subject: an enchanting carved white-stone talent monument obelisk on a circular stepped plaza with gentle glowing sky-blue and gold starlight runes etched into its pillars. Centered, nothing cropped, pure flat solid white background (#FFFFFF), no text, no UI.
  ```

### 第 5 批：家園環境設施（4 張 → `assets/homeland/`，建議 `256 × 256 px`、`1×1` 底座）

- `env_spirit_tree_wood.png`
  ```text
  Create a single 2D isometric environment prop sprite for a fantasy town builder. View: strict 2:1 diamond base footprint (1x1 tile). Style: crisp Japanese anime cel-shaded lineart with warm fantasy RPG palette, clean dark-brown outlines, light from top-left. Subject: a lush glowing emerald spirit tree with graceful curving trunk, sparkling lime-green foliage canopy, and tiny golden floating pollen motes. Centered, full silhouette uncropped, pure flat solid white background (#FFFFFF), no text, no UI.
  ```
- `env_water_spring_water.png`
  ```text
  Create a single 2D isometric environment prop sprite for a fantasy town builder. View: strict 2:1 diamond base footprint (1x1 tile). Style: crisp Japanese anime cel-shaded lineart with warm fantasy RPG palette, clean dark-brown outlines, light from top-left. Subject: a serene crystal-blue water spirit spring fountain pool ringed with smooth pale stones and two small glowing frost-blue crystal shards. Centered, full silhouette uncropped, pure flat solid white background (#FFFFFF), no text, no UI.
  ```
- `env_fire_crystal_fire.png`
  ```text
  Create a single 2D isometric environment prop sprite for a fantasy town builder. View: strict 2:1 diamond base footprint (1x1 tile). Style: crisp Japanese anime cel-shaded lineart with warm fantasy RPG palette, clean dark-brown outlines, light from top-left. Subject: a vibrant glowing crimson-amber fire elemental crystal cluster mounted on a neat carved stone pedestal with subtle warm ember aura. Centered, full silhouette uncropped, pure flat solid white background (#FFFFFF), no text, no UI.
  ```
- `env_earth_pillar_earth.png`
  ```text
  Create a single 2D isometric environment prop sprite for a fantasy town builder. View: strict 2:1 diamond base footprint (1x1 tile). Style: crisp Japanese anime cel-shaded lineart with warm fantasy RPG palette, clean dark-brown outlines, light from top-left. Subject: a sturdy carved ochre sandstone pillar wrapped with glowing amber-brown earth crystal clusters and small base boulders. Centered, full silhouette uncropped, pure flat solid white background (#FFFFFF), no text, no UI.
  ```

### 第 6 批：核心 UI 圖示（9 張 → `assets/icons/`，建議 `128 × 128 px`）

*(以下 9 張統一規格：Clean stylized fantasy RPG icon, crisp dark outlines, vibrant readable colors, subtle glossy highlight, matching warm wooden-and-gold mobile UI, centered with comfortable padding, pure flat solid white background `#FFFFFF`, NO border frame, NO text, NO numbers.)*

| 檔名 | 直接貼入的 Subject 描述 |
| :--- | :--- |
| `icon_hp.png` | `a glossy ruby-red heart potion vial representing health points (HP)` |
| `icon_mp.png` | `a luminous sapphire-blue teardrop mana gem representing mana points (MP)` |
| `icon_gold.png` | `a small sparkling stack of shiny fantasy gold coins` |
| `icon_wood_log.png` | `a neat bundle of warm brown tied timber wood logs` |
| `icon_stone_chunk.png` | `a chunk of rough chiseled grey quarry stone ore` |
| `icon_shard_wood.png` | `a vibrant emerald-green leaf-veined nature crystal shard` |
| `icon_shard_water.png` | `a translucent sky-blue teardrop water elemental crystal shard` |
| `icon_shard_fire.png` | `a blazing crimson-orange flame elemental crystal shard` |
| `icon_shard_earth.png` | `a rugged golden-amber faceted earth elemental crystal shard` |

> **小提示**：第 6 批可以一次請 Gemini 生一張單獨圖示，或是請他**在純白畫布上排成 3×3 九宮格無邊框、每個圖示留大間距**（單張品質通常更高，切圖也快）。
