-- DustFlip: 고정 데이터 — 분해 재료, 분해표, 주문·아이템 ID, 경매장 수수료.
--
-- 아이템·주문 ID는 게임 클라이언트 데이터(포에버 1.60.1.71427 의 ItemSparse·SpellName 표)에서 이름으로 확인했다.
-- 분해표는 "아이템 레벨"(템렙) 기준이다. 요구 레벨은 대략적인 기준일 뿐이고(보통 템렙 - 5),
-- 실제 결과를 정하는 건 템렙이다. 경매장 목록의 아이템 키에 템렙이 들어 있다.
local _, ns = ...

local Data = {}
ns.Data = Data

local DUST = { strange = 10940, soul = 11083, vision = 11137, dream = 11176, illusion = 16204 }
local ESS = {
    lmagic = 10938, gmagic = 10939, lastral = 10998, gastral = 11082, lmystic = 11134,
    gmystic = 11135, lnether = 11174, gnether = 11175, leternal = 16202, geternal = 16203,
}
local SHARD = {
    sglim = 10978, lglim = 11084, sglow = 11138, lglow = 11139, srad = 11177,
    lrad = 11178, sbril = 14343, lbril = 14344, nexus = 20725,
}
local EXTRA = { nature = 274030 }   -- 유연한 자연의 정수(포에버에 추가된 재료, v0.6.22. 아래 NATURE_ITEMS)
Data.DUST, Data.ESS, Data.SHARD, Data.EXTRA = DUST, ESS, SHARD, EXTRA

-- 시세를 보는 재료 전부. en/ko 는 클라이언트가 아이템 이름을 아직 모를 때만 쓰는 대체 이름.
Data.MATERIALS = {
    { id = DUST.strange, en = "Strange Dust", ko = "이상한 가루", kind = "dust" },
    { id = DUST.soul, en = "Soul Dust", ko = "영혼 가루", kind = "dust" },
    -- 주의: 한글 클라이언트에서 Vision Dust = "환상 가루", Illusion Dust = "환영 가루"(wowf.io 아이템 페이지로 확인).
    { id = DUST.vision, en = "Vision Dust", ko = "환상 가루", kind = "dust" },
    { id = DUST.dream, en = "Dream Dust", ko = "꿈가루", kind = "dust" },
    { id = DUST.illusion, en = "Illusion Dust", ko = "환영 가루", kind = "dust" },
    { id = ESS.lmagic, en = "Lesser Magic Essence", ko = "하급 마법의 정수", kind = "essence" },
    { id = ESS.gmagic, en = "Greater Magic Essence", ko = "상급 마법의 정수", kind = "essence" },
    { id = ESS.lastral, en = "Lesser Astral Essence", ko = "하급 별의 정수", kind = "essence" },
    { id = ESS.gastral, en = "Greater Astral Essence", ko = "상급 별의 정수", kind = "essence" },
    { id = ESS.lmystic, en = "Lesser Mystic Essence", ko = "하급 신비의 정수", kind = "essence" },
    { id = ESS.gmystic, en = "Greater Mystic Essence", ko = "상급 신비의 정수", kind = "essence" },
    { id = ESS.lnether, en = "Lesser Nether Essence", ko = "하급 황천의 정수", kind = "essence" },
    { id = ESS.gnether, en = "Greater Nether Essence", ko = "상급 황천의 정수", kind = "essence" },
    { id = ESS.leternal, en = "Lesser Eternal Essence", ko = "하급 영원의 정수", kind = "essence" },
    { id = ESS.geternal, en = "Greater Eternal Essence", ko = "상급 영원의 정수", kind = "essence" },
    { id = SHARD.sglim, en = "Small Glimmering Shard", ko = "희미하게 빛나는 작은 결정", kind = "shard" },
    { id = SHARD.lglim, en = "Large Glimmering Shard", ko = "희미하게 빛나는 큰 결정", kind = "shard" },
    { id = SHARD.sglow, en = "Small Glowing Shard", ko = "붉게 빛나는 작은 결정", kind = "shard" },
    { id = SHARD.lglow, en = "Large Glowing Shard", ko = "붉게 빛나는 큰 결정", kind = "shard" },
    { id = SHARD.srad, en = "Small Radiant Shard", ko = "찬란하게 빛나는 작은 결정", kind = "shard" },
    { id = SHARD.lrad, en = "Large Radiant Shard", ko = "찬란하게 빛나는 큰 결정", kind = "shard" },
    { id = SHARD.sbril, en = "Small Brilliant Shard", ko = "눈부신 작은 결정", kind = "shard" },
    { id = SHARD.lbril, en = "Large Brilliant Shard", ko = "눈부신 큰 결정", kind = "shard" },
    { id = SHARD.nexus, en = "Nexus Crystal", ko = "마력의 결정체", kind = "crystal" },
    -- 하이잘 정상·지하굴의 영웅템을 분해하면 원래 결과와 함께 나온다(v0.6.22, 아래 NATURE_ITEMS). 거래 가능, 50개 묶음.
    { id = EXTRA.nature, en = "Malleable Essence of Nature", ko = "유연한 자연의 정수", kind = "essence" },
}
Data.MATERIAL_BY_ID = {}
for _, m in ipairs(Data.MATERIALS) do Data.MATERIAL_BY_ID[m.id] = m end

-- 하급 정수 3개 = 상급 정수 1개(서로 바꿀 수 있음). 시세가 빠진 쪽을 채울 때만 쓴다.
Data.ESSENCE_PAIR = {}
for _, p in ipairs({
    { ESS.lmagic, ESS.gmagic }, { ESS.lastral, ESS.gastral }, { ESS.lmystic, ESS.gmystic },
    { ESS.lnether, ESS.gnether }, { ESS.leternal, ESS.geternal },
}) do
    Data.ESSENCE_PAIR[p[1]] = { other = p[2], factor = 1 / 3 }
    Data.ESSENCE_PAIR[p[2]] = { other = p[1], factor = 3 }
end

------------------------------------------------------------------ 분해표
-- 템렙 구간(lo~hi)은 게임 클라이언트 데이터 ItemDisenchantLoot 표(포에버 1.60.1.71427)의 경계를 따른다. 그 표는
-- 등급마다, 무기·방어구마다 구간을 따로 두고 구간마다 분해 결과 번호가 다르다. 맨 위 구간은 끝을 열어 둔다(hi = 999).
-- 그 표에 없는 템렙(고급·희귀는 5 미만, 영웅은 40 미만)은 분해 결과가 없다고 본다.
-- 구간마다 나오는 재료·개수·확률은 클래식 1.12 자료(classicdb.ch 의 아이템별 분해 결과, warcraft.wiki.gg 분해표)를
-- 따른다. 템렙 56 이상 녹템의 결정 확률과 템렙 21~30 무기의 정수는 우리 분해 기록으로 고쳤다(아래).

-- 녹색(고급) 장비. dust·essence = { 재료, 최소, 최대 }, shard = 결정(늘 1개). weaponEssence = 무기만 다른 정수(없으면 essence).
-- armor·weapon = 방어구·무기의 확률 { 가루, 정수, 결정 }(%). 무기는 대체로 가루와 정수의 확률이 방어구와 뒤바뀐다.
-- 템렙 51~55 무기는 클래식 자료대로 가루 22%·결정 3%다(v0.6.19. 그 전에는 방어구를 뒤바꾼 20%·5%).
-- 템렙 56 이상(v0.6.15): 결정이 클래식 값(방어구 5%, 무기 3%)보다 적게 나와 2.5%로 두고, 남는 몫을 가루에 더했다.
--   마부 캐릭터의 분해 기록(2026-12-09~14, 녹템 3,954회)에서 셌다: 템렙 56 이상 1,707회에서 결정 42회(2.5%, 95% 구간
--   1.8~3.3%). 가루·정수·결정이 무기 1,280회는 24.1·73.7·2.3%, 방어구 388회는 76.8·20.1·3.1%(기록에 분류가 없어
--   적힌 기대값으로 무기·방어구를 가렸다). 템렙 55 이하는 2,247회에서 결정 5.3%로 표와 같다.
-- 템렙 21~30 무기의 정수는 별의 정수가 아니라 상급 마법의 정수다(v0.6.20. v0.6.19는 클래식 자료 표대로 별의 정수로 셌다).
--   마부 캐릭터의 분해 기록(2026-12-15)에서 템렙 26~30 녹색 무기 130회가 상급 마법의 정수 104회·영혼 가루 21회·희미하게
--   빛나는 큰 결정 5회였고 상급 별의 정수는 0회였다(같은 구간 방어구 34회는 상급 별의 정수 8회). 21~25 무기는 우리
--   기록이 없지만, 와우헤드 포에버의 분해 자료(21~25 무기 8,726회에서 상급 마법의 정수 75%, 26~30 무기 5,061회도 75%)와
--   클래식 공식 서버 사용자 보고(블리자드 포럼 2019)가 모두 같다.
local function green(lo, hi, dust, essence, shard, armor, weapon, weaponEssence)
    return { lo = lo, hi = hi, dust = dust, essence = essence, shard = shard, armor = armor, weapon = weapon,
        weaponEssence = weaponEssence }
end
Data.GREEN = {
    --    템렙       가루                      정수                      결정          방어구 %            무기 %   (다음 줄: 무기만 다른 정수)
    green(5, 15,   { DUST.strange, 1, 2 },   { ESS.lmagic, 1, 2 },    nil,          { 80, 20, 0 },      { 20, 80, 0 }),
    green(16, 20,  { DUST.strange, 2, 3 },   { ESS.gmagic, 1, 2 },    SHARD.sglim,  { 75, 20, 5 },      { 20, 75, 5 }),
    green(21, 25,  { DUST.strange, 4, 6 },   { ESS.lastral, 1, 2 },   SHARD.sglim,  { 75, 15, 10 },     { 15, 75, 10 },
        { ESS.gmagic, 1, 2 }),
    green(26, 30,  { DUST.soul, 1, 2 },      { ESS.gastral, 1, 2 },   SHARD.lglim,  { 75, 20, 5 },      { 20, 75, 5 },
        { ESS.gmagic, 1, 2 }),
    green(31, 35,  { DUST.soul, 2, 5 },      { ESS.lmystic, 1, 2 },   SHARD.sglow,  { 75, 20, 5 },      { 20, 75, 5 }),
    green(36, 40,  { DUST.vision, 1, 2 },    { ESS.gmystic, 1, 2 },   SHARD.lglow,  { 75, 20, 5 },      { 20, 75, 5 }),
    green(41, 45,  { DUST.vision, 2, 5 },    { ESS.lnether, 1, 2 },   SHARD.srad,   { 75, 20, 5 },      { 20, 75, 5 }),
    green(46, 50,  { DUST.dream, 1, 2 },     { ESS.gnether, 1, 2 },   SHARD.lrad,   { 75, 20, 5 },      { 20, 75, 5 }),
    green(51, 55,  { DUST.dream, 2, 5 },     { ESS.leternal, 1, 2 },  SHARD.sbril,  { 75, 20, 5 },      { 22, 75, 3 }),
    green(56, 60,  { DUST.illusion, 1, 2 },  { ESS.geternal, 1, 2 },  SHARD.lbril,  { 77.5, 20, 2.5 },  { 22.5, 75, 2.5 }),
    green(61, 999, { DUST.illusion, 2, 5 },  { ESS.geternal, 2, 3 },  SHARD.lbril,  { 77.5, 20, 2.5 },  { 22.5, 75, 2.5 }),
}

-- 파란(희귀) 장비: 결정 1개(수거기 보너스 없음).
-- 다만 템렙 5~20(포에버가 새로 둔 구간)은 녹템과 같은 결과를 준다(asGreen: 가루·정수, 16~20은 결정 5%. v0.6.21, 그 전에는
--   희미하게 빛나는 작은 결정 1개로 셌다). 와우헤드 포에버의 분해 자료(2026-12-15)에서 템렙 15 파란 허리띠 2종 874회가
--   이상한 가루 78%·하급 마법의 정수 22%였고 결정은 0회, 템렙 18~20 파란 무기는 상급 마법의 정수가 75% 안팎이었다.
--   템렙 21 이상 파란템은 결정만 나왔다.
-- 템렙 56 이상에서 마력의 결정체가 0.5%쯤 나온다(클래식 자료, 와우헤드 포에버 0.4~0.6%). 비싼 재료라 기대값을 올리지
--   않게 아직 넣지 않았다(우리 기록 85회에서는 0회).
Data.BLUE = {
    { lo = 5, hi = 20, asGreen = true },        { lo = 21, hi = 25, shard = SHARD.sglim },
    { lo = 26, hi = 30, shard = SHARD.lglim },  { lo = 31, hi = 35, shard = SHARD.sglow },
    { lo = 36, hi = 40, shard = SHARD.lglow },  { lo = 41, hi = 45, shard = SHARD.srad },
    { lo = 46, hi = 50, shard = SHARD.lrad },   { lo = 51, hi = 55, shard = SHARD.sbril },
    { lo = 56, hi = 999, shard = SHARD.lbril },
}

-- 보라(영웅) 장비: shard 를 min~max 개.
-- 템렙 56 이상은 마력의 결정체가 늘 나오지는 않는다(v0.6.22. 그 전에는 결정체 100%로 셌다). chance 만큼 결정체, 나머지는
--   alt(눈부신 큰 결정 2~4개)다. 와우헤드 포에버의 분해 자료(2026-12-16)에서 두 재료 목록에 다 실린 템렙 61 이상 보라템
--   11종은 결정체와 큰 결정을 더한 횟수가 분해 횟수와 꼭 같았다(2,052회 중 결정체 1,429회 = 70%). 결정체 목록에 실린
--   보라템 전체로는 56~60이 84%(243회), 61 이상이 80%(3,859회)였다(그 목록은 잘려 있어 결정체가 많은 아이템 쪽으로 조금
--   치우친다). 아이템마다 47~100%로 차이가 커서, 결정체를 넉넉히 잡지 않게 56~60은 80%, 61 이상은 75%로 센다.
--   결정체는 56~60이 1개, 61 이상이 1·2개 반반, 큰 결정은 2·3·4개가 고르게 나왔다(와우헤드의 개수 비율).
--   우리 분해 기록에는 템렙 56 이상 보라템이 아직 없다(inferred).
Data.PURPLE = {
    { lo = 40, hi = 45, shard = SHARD.srad, min = 2, max = 4 },
    { lo = 46, hi = 50, shard = SHARD.lrad, min = 2, max = 4 },
    { lo = 51, hi = 55, shard = SHARD.sbril, min = 2, max = 4 },
    { lo = 56, hi = 60, shard = SHARD.nexus, min = 1, max = 1, chance = 0.8, alt = { SHARD.lbril, 2, 4 },
        inferred = true },
    { lo = 61, hi = 999, shard = SHARD.nexus, min = 1, max = 2, chance = 0.75, alt = { SHARD.lbril, 2, 4 },
        inferred = true },
}

-- 유연한 자연의 정수가 함께 나오는 장비(v0.6.22): 하이잘 정상·지하굴(포에버 1.60.1에 추가)에서 나오는 영웅 무기·방어구
--   212종(템렙 62~75). 그 정수의 설명(게임 데이터: "하이잘 정상 또는 지하굴의 아이템을 마력 추출하여 얻습니다")과
--   와우헤드 포에버의 두 지역 전리품 목록(2026-12-16)으로 골랐다. 클래식에도 있는 아이템(Eskhandar's Pelt)과 다른
--   곳에서도 얻는 아이템(Valiant's Waistguard)은 뺐다.
-- 분해하면 원래 결과에 더해 1개: 와우헤드 포에버의 분해 자료에서 이 지역 영웅템 2종(Snowrunners, Rootsilk Cuffs)이
--   19회 중 18회 주었다(95%). 그 2종은 마력의 결정체도 18회 함께 주었다.
-- 목록에 없는 아이템도 분해해서 이 정수가 나오면 기억해 두고(ns.db.natureItems, Valuation.LearnNature) 다음부터 센다.
Data.NATURE_CHANCE = 0.95
Data.NATURE_LEVEL = 62              -- 이 정수가 나오는 가장 낮은 템렙(재료 고르기 창의 템렙 칸 "62+")
Data.NATURE_ITEMS = {}
for _, id in ipairs({
    278202, 278203, 278204, 278205, 278206, 278207, 278208, 278209, 278210, 278211, 278212, 278213,
    278214, 278215, 278216, 278217, 278218, 278219, 278220, 278221, 278222, 278226, 278227, 278229,
    278236, 278237, 278238, 278239, 278240, 278247, 278248, 278250, 278251, 278253, 278254, 278255,
    278256, 278257, 278258, 278259, 278260, 278263, 278264, 278266, 278267, 278268, 278269, 278270,
    278271, 278272, 278273, 278274, 278275, 278277, 278278, 278280, 278294, 278295, 278296, 278297,
    278298, 278299, 278300, 278301, 278302, 278303, 278304, 278305, 278306, 278307, 278309, 278310,
    278311, 278312, 278313, 278314, 278315, 278317, 278318, 278319, 278320, 278321, 278322, 278389,
    278390, 278394, 278405, 278407, 278409, 278410, 278412, 278413, 278414, 278416, 278417, 278418,
    278419, 278420, 278421, 278422, 278424, 278425, 278426, 278427, 278429, 278443, 278445, 278447,
    278449, 278450, 278453, 278454, 278456, 278457, 278464, 278473, 278474, 278475, 278480, 278481,
    278496, 278497, 278501, 278503, 278505, 278508, 278509, 278510, 278511, 278513, 278514, 278519,
    278520, 278524, 278526, 278537, 278538, 278539, 278541, 278542, 278544, 278546, 278547, 278555,
    278607, 278611, 278614, 278615, 278616, 278656, 278657, 278658, 278659, 278660, 278661, 278662,
    278663, 278664, 278666, 278667, 278668, 278669, 278914, 278918, 278919, 278920, 278921, 278927,
    278928, 278929, 278930, 278931, 278932, 278933, 278934, 278935, 278936, 278938, 278939, 278942,
    278947, 278958, 278959, 278960, 278961, 278962, 278963, 278991, 278992, 279482, 279484, 279485,
    279486, 279487, 279488, 279489, 279493, 279494, 279495, 279496, 279497, 279511, 279512, 279513,
    279514, 279515, 279516, 279517, 279518, 279519, 280207, 291869,
}) do Data.NATURE_ITEMS[id] = true end

-- 재료마다 나오는 템렙 범위(v0.6.13): MAT_LEVELS[itemID] = { 최소, 최대 }(최대 999 = 위로 끝까지). 위 분해표에서 센다.
-- 유연한 자연의 정수는 정해진 아이템에서만 나오지만, 템렙으로는 NATURE_LEVEL 이상(위로 끝까지)으로 둔다(v0.6.22).
-- 보라(영웅)는 녹색·파랑에서 안 나오는 재료(마력의 결정체)에만 쓴다: 템렙 40~45 영웅은 드물어, 작은 찬란 결정의
-- 범위를 영웅 쪽으로 넓히지 않는다. 재료 고르기 창(UI/Panel.lua)이 이 범위로 낮은 재료부터 늘어놓는다.
Data.MAT_LEVELS = {}
do
    local lv = Data.MAT_LEVELS
    local function cover(id, lo, hi)
        local r = lv[id]
        if r then
            r[1], r[2] = math.min(r[1], lo), math.max(r[2], hi)
        else
            lv[id] = { lo, hi }
        end
    end
    for _, row in ipairs(Data.GREEN) do
        cover(row.dust[1], row.lo, row.hi)
        cover(row.essence[1], row.lo, row.hi)
        if row.weaponEssence then cover(row.weaponEssence[1], row.lo, row.hi) end
        if row.shard and (row.armor[3] > 0 or row.weapon[3] > 0) then cover(row.shard, row.lo, row.hi) end
    end
    for _, row in ipairs(Data.BLUE) do
        if row.shard then cover(row.shard, row.lo, row.hi) end
    end
    local fromGear = {}
    for id in pairs(lv) do fromGear[id] = true end
    for _, row in ipairs(Data.PURPLE) do
        if not fromGear[row.shard] then cover(row.shard, row.lo, row.hi) end
    end
    lv[EXTRA.nature] = { Data.NATURE_LEVEL, 999 }
end

-- 재료를 낮은 것부터: 나오는 템렙의 최대, 최소, 가루·정수·결정·결정체 순. 어떤 재료 위에 있는 재료는 모두 그 재료보다
-- 높은 템렙에서 나오지 않는다(재료 고르기 창에서 Shift+클릭으로 위쪽을 한꺼번에 끄고 켠다).
Data.MATERIALS_BY_LEVEL = {}
do
    local order, kinds = {}, { dust = 1, essence = 2, shard = 3, crystal = 4 }
    for i, m in ipairs(Data.MATERIALS) do
        order[m.id] = i
        Data.MATERIALS_BY_LEVEL[i] = m
    end
    local function key(m) return Data.MAT_LEVELS[m.id] or { 0, 0 } end
    table.sort(Data.MATERIALS_BY_LEVEL, function(a, b)
        local ra, rb = key(a), key(b)
        if ra[2] ~= rb[2] then return ra[2] < rb[2] end
        if ra[1] ~= rb[1] then return ra[1] < rb[1] end
        local ka, kb = kinds[a.kind] or 9, kinds[b.kind] or 9
        if ka ~= kb then return ka < kb end
        return order[a.id] < order[b.id]
    end)
end

Data.CLASS_WEAPON, Data.CLASS_ARMOR = 2, 4
Data.FISHING_POLE_SUBCLASS = 20                       -- 낚싯대: 분해 불가
Data.COSMETIC_SUBCLASS = 5                            -- 방어구 '장식' 분류: 분해 불가
Data.NO_DE_EQUIPLOC = { INVTYPE_BODY = true, INVTYPE_TABARD = true }   -- 속옷·휘장: 분해 불가

-- 아케인 샐비저(Arcane Salvager)의 한글 이름은 "비전 수거기", 설계도는 "도면: 비전 수거기".
Data.DISENCHANT_SPELL = 13262                         -- 마력 추출
-- 마력 추출 주문 아이콘을 게임에서 못 읽을 때 쓰는 그림: 클래식의 마력 추출 아이콘. .toc 의 IconTexture 와 같게 둔다.
-- (리테일의 마력 추출 아이콘인 INV_Enchant_Disenchant(분홍 가루)는 이 게임의 주문 아이콘과 다르다.)
Data.DISENCHANT_ICON = "Interface\\Icons\\Spell_Holy_RemoveCurse"
Data.SALVAGER_ITEM = 279985                           -- 비전 수거기(설치물)
Data.SALVAGER_RECIPE_SPELL = 1263056                  -- 비전 수거기 제작 주문
Data.SALVAGER_BLUEPRINT = 273103                      -- 도면: 비전 수거기
Data.SALVAGER_AURA = 1283701                          -- 샐비저 근처 버프(Boosted Disenchanting)
Data.SALVAGER_AURA_NAMES = { ["Boosted Disenchanting"] = true }
Data.SALVAGER_DURATION = 15 * 60                      -- 설치물이 남아 있는 시간
-- 수거기 버프가 있으면 녹템의 가루·정수는 최대 개수가 1 늘고(최소는 그대로) 그 사이에서 고르게 나온다. 그래서 평균은
-- 가루·정수 모두 +0.5개(늘어난 수의 절반)다. 결정·결정체는 그대로. 블리자드는 수치를 공개하지 않았다.
-- 분해 기록 1,772회(2026-12-09~11, 녹템, [분해] 버튼의 버프 잠금을 켜고 분해)로 확인했다(v0.6.13):
--   1~2개 구간 → 1~3개: 가루 823회에서 1·2·3개가 285·267·271회(평균 1.98), 정수 639회에서 207·226·206회(평균 2.00)
--   2~5개 → 2~6개: 가루 119회에서 2~6개가 25·19·23·26·26회(평균 4.08)
--   2~3개 → 2~4개: 정수 100회에서 39·31·30회(평균 2.91). 결정은 91회 모두 1개
-- v0.6.12까지는 정수를 +0.33개로 셌다.
Data.SALVAGER_PLUS = { dust = 1, essence = 1 }        -- 최대 개수에 더하는 수(결과 확률의 초록 최대 개수)
Data.SALVAGER_BONUS = { dust = 0.5, essence = 0.5 }   -- 평균으로 더 나오는 개수(기대값. 고르게 나와서 위의 절반)

-- 판매 수수료: 진영 경매장 5%, 중립(블랙워터: 무법항·가젯잔·눈망루) 15%.
Data.CUT = { faction = 0.05, neutral = 0.15 }
