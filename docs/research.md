# Этап 0 — исследование

Справочник для разработки режима «Зачистка». Пополняется по шагам 0.2–0.12 плана.

## Слои файлов gamedata

Игра собирает `gamedata` из слоёв; побеждает последний:

1. **base db** — архивы Anomaly 1.5.3. Распакованы в `~/Games/STALKER/anomaly-unpacked/base/`
   (413 скриптов, 3129 LTX). Не в `gamedata` и не в репозитории.
2. **`ANOMALY/gamedata`** — файлы Modded Exes (202 файла, 75 скриптов).
3. **Моды MO2** — по `profiles/G.A.M.M.A/modlist.txt`: верхняя строка = высший приоритет.

`tools/who_overrides.sh scripts/<файл>` показывает, в каких слоях лежит файл (последний побеждает);
`-g 'scripts/*маска*'` — поиск по маске. Перед monkeypatch чужой функции — проверять им, чья версия активна.

Распаковка (повторить при обновлении Anomaly):

```bash
cd ~/Games/STALKER/ANOMALY/tools && WINEPREFIX=<отдельный префикс> wine converter.exe -unpack -xdb 'Z:\home\madcoder\Games\STALKER\ANOMALY\db\configs\scripts.db0' -dir 'Z:\home\madcoder\Games\STALKER\anomaly-unpacked'
```

(то же для `configs.db0`; затем переложить в `base/`).

Ключевые справочные файлы (base):

| Файл | Зачем |
|---|---|
| `lua_help.script`, `lua_help_ex.script` | Сигнатуры функций движка (не исполняется, только документация) |
| `axr_main.script` | Таблица `intercepts` — список базовых колбэков |
| `_g.script` | Глобальные утилиты: `alife_create`, `alife_release`, `IsHardcoreMode`, `CreateTimeEvent` |
| `debug_cmd_list.script` | Отладочные команды: спавн отрядов, телепорт — готовые примеры |
| `game_fast_travel.script` | Телепорт игрока внутри уровня и между уровнями |
| `sim_board.script`, `sim_squad_scripted.script`, `smart_terrain.script` | Отряды, смарты, A-Life |
| `xr_effects.script` | `create_squad`, `start_surge`/`stop_surge` и др. эффекты логики |
| `utils_item.script`, `utils_stpk.script` | Предметы, их серверные данные (апгрейды, аддоны, патроны) |
| `gamemode_ironman.script`, `gamemode_azazel.script` | Базовые режимы: смерть, сохранения |

## Таблица API

| Задача | API | Где пример |
|---|---|---|
| Телепорт внутри уровня | `db.actor:set_actor_position(vector)` | `game_fast_travel.script:118` |
| Переход на другой уровень | `ChangeLevel(pos, lvid, gvid, VEC_ZERO, true)` | `game_fast_travel.script:121` |
| Затемнение | `level.add_pp_effector("black_infinite.ppe", id, true)` / `level.remove_pp_effector(id)` | Soulslike `soulslike_scenarios.script:928` |
| Блокировка ввода | `level.disable_input()` / `level.enable_input()` | `gamemode_azazel.script` |
| Отложенный вызов | `CreateTimeEvent(ev_id, act_id, sec, fn, ...)` (fn вернёт `true` — событие снимается) | `_g.script`, Soulslike |
| Перемотка времени | `level.change_game_time(d, h, m)` | `game_fast_travel.script:111` |
| Спавн отряда на смарте | `SIMBOARD:create_squad(smart_se, squad_section)` | `sim_board.script:131`, `debug_cmd_list.script:2057` |
| Смарт по имени | `SIMBOARD.smarts_by_names[name]` | `xr_effects.script:3365` |
| Удержание отряда | поле `squad.scripted_target` (имя смарта), сохраняется в пакете | `sim_squad_scripted.script:102,940` |
| Перенос объекта в alife | `alife():teleport_object(id, gvid, lvid, pos)` (Modded Exes; проверять `if alife().teleport_object`) | `debug_cmd_list.script:2019` |
| Удаление объекта | `alife_release(se_obj)` | `_g.script` |
| Метка на карте | `level.map_add_object_spot_ser(id, spot_type, hint)` | `game_setup.script`, `item_backpack.script` |
| Выброс / пси-шторм | `surge_manager`, `psi_storm_manager.is_started()`, `xr_effects.start_surge/stop_surge` | `game_fast_travel.script:100` |
| Хранилище режима в сейве | `alife_storage_manager.get_state().<ключ>` (таблица, пишется в сейв) | Soulslike `get_soulslike_state()` |
| Сериализация предмета | `utils_stpk.get_weapon_data/set_weapon_data`, `get_ammo_data`, `get_item_data` | Ironman Roguelite `roguelite_manager.script:188,246` |

## Колбэки

**Базовые** (`axr_main.script`, `intercepts`), нужные режиму:
`actor_on_before_death` (отмена смерти: `flags.ret_value = false`), `actor_on_first_update`,
`actor_on_update`, `actor_on_before_hit`, `actor_on_hit_callback`, `actor_on_item_use`,
`actor_on_item_take_from_box`, `actor_on_item_put_in_box`, `actor_on_weapon_fired`, `actor_on_sleep`,
`npc_on_net_spawn`, `npc_on_death_callback`, `npc_on_hit_callback`, `npc_on_before_hit`,
`npc_on_hear_callback`, `npc_on_fighting_actor`, `npc_on_item_take`, `npc_on_get_all_from_corpse`,
`monster_on_death_callback`, `squad_on_npc_creation`, `squad_on_npc_death`, `squad_on_enter_smart`,
`squad_on_update`, `smart_terrain_on_update`, **`on_try_respawn`** (блок респавна смартов),
**`fill_start_position`** (стартовая точка новой игры), `on_before_level_changing`, `on_level_changing`,
`map_spot_menu_add_property` / `map_spot_menu_property_clicked` (пункты контекстного меню метки),
`save_state` / `load_state`, `on_game_load`, `on_before_save_input`, `on_console_execute`, `on_key_press`.

**Modded Exes** (`AddScriptCallback` в слоях 1–2), особенно полезные:

- Карта: `on_map_right_click`, `on_map_spot_selected` — кандидаты на выбор точки входа кликом по карте КПК (0.10).
- AI: `npc_on_enemy_selected`, `npc_on_combat_action_changed`, `npc_on_member_death_reaction`,
  `npc_on_danger_location_add`, `npc_on_take_cover_destination`, `npc_on_best_cover_changed`,
  `npc_on_weapon_shot_start` — для тревоги и тактики отряда (0.6).
- Прочее: `on_before_play_level_music`, `on_before_play_ambient_bed` (смена музыки при зачистке),
  `on_before_hit_after_calcs`, `server_object_on_register`.

## Образец: Soulslike Gamemode (338)

**Галочка в «Новой игре»** (`souslike_gamemode_injector_mcm.script`):
- Сохраняет оригиналы `ui_mm_faction_select.UINewGame.Main_Controls / Main_CallBacks / OnStartGame /
  OnCheckSetAzazel` и подменяет их обёртками.
- `Main_Controls`: двигает чужие галочки (`ck_story`, `ck_azazel_mode`, `ck_survival`; учитывает
  `efp_utils_mcm`), создаёт свою из XML (`CScriptXmlInit`, `InitStatic`/`InitCheck` в `self.templ_options`),
  `self:Register(...)`, `self.ck_states[...] = false`.
- `OnStartGame`: пишет флаг в `axr_main.config` (`character_creation`, `new_game_<mode>`), `config:save()`,
  потом зовёт оригинал.
- Взаимоисключение: в обработчиках снимает галочки Azazel и Hardcore.
- `on_game_load`: переносит флаг из `axr_main.config` в `alife_storage_manager.get_state()` (сейв)
  и стирает из конфига — флаг живёт в сохранении, а не в общем конфиге.
- Проверка режима: `config:r_value(...) == true or get_state().enable_<mode> == true` (как `IsHardcoreMode` в `_g.script`).

**Смерть** (`soulslike.script:497`): `actor_on_before_death(who, flags)` → `flags.ret_value = false`
отменяет смерть. Дальше: `set_health_ex`, обнуление `radiation`/`bleeding`/`psy_health`/`power`,
`black_infinite.ppe`, через 1 с `ChangeLevel` в точку респауна (даже на том же уровне — так надёжнее
сбрасывается состояние), остановка выброса и шторма. Исключение для арены Бара (`has_alife_info("bar_arena_fight")`).
Предметы игрока: `db.actor:iterate_inventory(fn)` + `transfer_item`/`alife_release`.

**Сохранения** (`soulslike.script:522,639`):
- `on_before_save_input(flags, type, text)` → `flags.ret = true` запрещает сохранение из UI/клавиш,
  сообщение через `actor_menu.set_msg`.
- Свой сейв: `exec_console_cmd("save <имя>")` под паузой (`device():pause`).
- `on_console_execute("save", ...)` — после сейва удаляет прочие сейвы этого забега (по `uuid`
  в `alife_storage_manager.decode(...)`), с бэкапом. Удаление — `ui_load_dialog.delete_save_game(name)`.

**Состояние**: всё в `alife_storage_manager.get_state().soulslike` (таблица по ленивой инициализации);
`save_state` дописывает то, что живёт в памяти (логика сценария), потому что `ChangeLevel` перезагружает скрипты.

## Образец: Ironman Roguelite (208)

- Работает поверх базового `gamemode_ironman.script` (проверка `IsHardcoreMode()`).
- `roguelite_manager.script`: `serialize_item(se_obj)` / `restore_item(...)` — сохранение и пересоздание
  предмета с состоянием, апгрейдами, аддонами, патронами в магазине и типом патронов через `utils_stpk`.
  Фильтрует квестовые предметы. **Основа для переноса ящиков (0.8)**. Проверить: сохраняются ли
  GAMMA-данные, которые лежат вне пакета (состояние деталей оружия и т. п.).

## Выводы для режима

1. Флаг режима: как Soulslike — `axr_main.config` при создании, затем `alife_storage_manager.get_state().zch`.
   В `zch_main.is_active()` — то же условие, плюс исключить одновременный Hardcore/Azazel/Soulslike.
2. Состояние режима целиком в `get_state().zch`; `m_data` из `save_state` не нужен.
3. Респаун после смерти — через `ChangeLevel` в хайдаут по образцу Soulslike.
4. Запрет сохранений — `on_before_save_input` (`flags.ret = true`); автосейв — `exec_console_cmd("save ...")`
   под паузой; один слот — удалять прочие сейвы забега по `uuid`.
5. Выбор точки входа на карте выглядит реальным через `on_map_spot_selected` / меню метки — проверить в 0.10.
6. Для AI есть богатые колбэки Modded Exes — шанс сделать тактику без переписывания AI (0.6).

## 0.4. Телепорт (реализация: `zch_travel.script`)

- Штатный образец — `ui_sr_teleport.script`: `level.add_pp_effector("sleep_fade.ppe", id, false)` затемняет и
  проявляет экран; перенос через `CreateTimeEvent(..., 3, ...)`, пока экран тёмный. `_g.ChangeLevel(pos, lvid,
  gvid, angle, true)` делает то же для другого уровня (флаг `anim`); код после `ChangeLevel` не выполняется.
- `CreateTimeEvent` считает реальное время (`time_global`), функция должна вернуть `true`, чтобы событие снялось.
- Направление взгляда: сохранять `-db.actor:direction():getH()`, восстанавливать `db.actor:set_actor_direction(yaw)`
  (так в `dialogs_warlab.script`). Знак подтверждён в игре: `zch pos` → `zch back` вернул тот же взгляд.
- Точку вне AI-сетки видно по `level.vertex_id(pos) >= 4294967295`.
- Точку смарта любого уровня даёт `SIMBOARD.smarts_by_names[name]` (`position`, `m_level_vertex_id`,
  `m_game_vertex_id`); уровень — `alife():level_name(game_graph():vertex(gvid):level_id())`.
- **Проверено в игре (2026-12-17):** `zch back` и `zch tp_smart` внутри Свалки — затемнение, перенос,
  возврат управления; `zch tp_smart esc_smart_terrain_2_12` со Свалки — `ChangeLevel` на Кордон с загрузкой,
  состояние режима (`run`) после перехода сохранилось. Ошибок от наших скриптов нет.
- Точка смарта (`position`) — это центр смарта, а не точка высадки: для энкаунтеров точки входа/выхода
  размечаем отдельно (`zch pos`, шаг 0.9). Направление взгляда у смарта нет (yaw=0).

## 0.5. Отряды (реализация: `zch_squad.script`)

- Создание: `SIMBOARD:create_squad(smart_se, squad_section)` — создаёт отряд и NPC, привязывает к смарту,
  шлёт `squad_on_npc_creation`.
- **GAMMA:** `sim_board.script` и `sim_squad_scripted.script` переопределены модом «G.A.M.M.A. ZCP 1.4 Balanced
  Spawns» (SMR). Его `create_squad` вызывает `smr_pop.adjust_squad_size`, который для секций с `common = true`
  меняет число людей в отряде. Секции энкаунтеров — без `common`, тогда состав точный (`npc = ...`).
- Удержание: `squad.scripted_target = <имя смарта>`. В `specific_update` отряд идёт к цели, стоит `idle_time`,
  потом снова получает ту же цель — с A-Life не уходит. Поле пишется в сейв самим отрядом
  (`STATE_Write`, строка `"nil"` = нет цели). Снять удержание — `scripted_target = nil`.
- Удаление: `alife_release(squad)` → `squad:remove_squad()` (снимает с смарта и освобождает NPC).
- Отслеживание: `state().squads[id] = {section, smart}`; записи исчезнувших отрядов убираются в `list()`.
- Онлайн-позиция NPC — `level.object_by_id(id):position()`, офлайн — `alife_object(id).position`.
- **Проверено в игре (2026-12-17), частично:** отряд создаётся, сразу `action=1` (дошёл), участник в 14 м от
  центра смарта, `target` выставлен; ошибки `error in stalker ... with visual` для нашего отряда нет.
- **Не проверено (тест пропущен по решению автора):** удержание при ожидании, в офлайне и после
  сохранения/загрузки. Проверится само на этапе 1 (шаги 1.6, 1.12); если отряды уходят — смотреть сюда первым.
- Отладочные команды создают `state().zch` и в обычной игре (сейв с `active=false, schema=1`). На этапе 1
  отслеживание отрядов — только при `is_active()`.

## 0.6. Тревога и AI (реализация: `zch_ai.script`)

**Что есть в Anomaly + GAMMA:**
- Боевой AI — движковый (`xr_combat`, укрытия, гранаты). Вход в бой: `npc:best_enemy()`; `xr_combat_ignore`
  шлёт `npc_on_fighting_actor`, когда NPC начинает бой с игроком.
- Настороженность — `xr_danger`: `npc:best_danger()` (`danger_object`: труп, рикошет, попадание, граната,
  звук врага); колбэк `npc_on_eval_danger`.
- Слух — `xr_hear` → `npc_on_hear_callback(npc, who_id, s_type, dist_sqr, power, pos)`; `s_type` строкой
  (`WPN_shoot`, `WPN_hit`, `ITM_drop`, `MST_step`…); дистанция — **квадрат** (`distance_to_sqr`).
- `npc_on_hit_callback(npc, amount, dir, who, bone)`, `npc_on_death_callback(victim, who)`.
- GAMMA «374- Stealth Kill Detection Fix»: тихое убийство шлёт `npc_on_death_callback` с **оружием игрока**
  как убийцей и свой колбэк `npc_on_silent_kill_callback(victim, killer, weapon, melee)`.
- GAMMA «G.A.M.M.A. AI Rework» (`tactical_behavior.script`, `schemes_ai_gamma.script`): оборонительная стойка
  и «терпение» по рангу (новичок чаще бросается в атаку), реакция на попадания. Отключается
  `_G.GAMMA_AI.disabled = true`. Также «LSZ AI Tweaks», «NPCs Faster Reactions», «Close Quarter Combat».
- Общей тревоги отряда в движке нет: каждый NPC узнаёт об игроке сам (увидел/услышал/попали).
  Сообщить NPC о игроке можно `npc:make_object_visible_somewhen(actor)`.
- Позиции без патрульных путей: схема `axr_beh` (Alundaio) принимает `target = lvid:<вершина>` — NPC идёт
  в вершину и ждёт там с анимацией `wait_anim` (guard / hide…). Патрули (`target = waypoint`) требуют путей
  из all.spawn. Логику назначаем как `axr_companions.setup_companion_logic`: снять NPC со смарта
  (`unregister_npc`), `xr_logic.configure_schemes` + `activate_by_section` с LTX из `create_ini_file(text)`,
  положенным в `db.dynamic_ltx[name]` (xr_logic сохраняет имя `*name` и при загрузке ищет его там —
  поэтому LTX пересоздаём в `load_state`, он приходит до загрузки NPC).

**Прототип:** тревога отряда calm → alert → combat по событиям выше, счётчик тихих убийств, опция
распространения боя на отряд; пост NPC в точке игрока (`zch ai post`).

**Отряд из одного NPC (замечено в игре):** у стандартных секций состав случайный (`npc_random`,
`npc_in_squad = 1, 3`), а GAMMA SMR ещё и уменьшает `common`-отряды. Свои секции — в
`configs/misc/squad_descr/squad_descr_zch.ltx` (подхватывается `#include "squad_descr_*.ltx"`): без `common`,
состав списком `npc = ...`, `relationship = enemy`.

**Тестовый бой:** `zch test atp [nokit]` — сценарии в `configs/zch/test_scenarios.ltx`: 6 бандитов на АТП
(`esc_smart_terrain_7_11`), высадка на «Холме за АТП» (`esc_smart_terrain_8_10`, ~125 м) лицом к цели,
снаряжение (нож, АК-74, ПМ, патроны, «Заря», респиратор, аптечки, гранаты). Инвентарь сначала очищается
(кроме `keep`: КПК, фонарик), через 1 с предметы надеваются: слот = `SYS_GetParam(2, sec, "slot") + 1`
(как в `ui_inventory`), `db.actor:move_to_slot`, оружию — `set_ammo_elapsed(ammo_mag_size)`,
`activate_slot(3)`. Проверено в игре: бой на АТП идёт, «нормальная заварушка». Позиции врагов — работы смарта АТП (стандартные
посты/лагерь смарта); свои посты — `zch ai post` или точки из `zch pos` на этапе 1.

**Скрытность не проверяем** (решение автора, 2026-12-17): тихие убийства и `npc_on_silent_kill_callback`
остаются непроверенными до челленджей (этап 3).

**Проверить в игре** (результат — вывод риска №1, §7 спеки):
- поднимается ли тревога правильно и вовремя; остаётся ли отряд calm при тихом убийстве ножом / с глушителем;
- что делает отряд без распространения и с ним (`zch ai propagate on`): обходят ли, давят ли огнём;
- идёт ли NPC на пост, стоит ли там, возвращается ли после боя; переживает ли пост сохранение/загрузку.

## 0.7. Тишина: «пустая Зона» (реализация: `zch_silence.script`)

**Решение автора (2026-12-17):** в режиме A-Life выключен целиком — нет случайных отрядов людей и мутантов,
кроме отрядов энкаунтеров; выбросов и пси-штормов нет. Гарантия тишины после зачистки (§3.7) получается
сама собой, вопрос «радиуса тишины» снимается. Модификатор «выброс» (§3.11) — позже, отдельным флагом.

- Респаун смартов: `on_try_respawn(smart, flags)` → `flags.disabled = true` (есть и в ZCP-версии
  `smart_terrain.script`).
- Выброс / пси-шторм: `on_before_surge(flags)` / `on_before_psi_storm(flags)` → `flags.allow = false`;
  проверяются и при старте, и на первом апдейте после загрузки (идущий выброс завершается).
- Кроме смартов отряды создают: популяция ZCP/SMR (`smr_pop`), «Night Mutants», «Guards Spawner», задания
  (`tasks_*`, `xr_effects`, «New Storylines»). Поэтому «уборщик»: отряд при регистрации
  (`server_entity_on_register`, тип `sim_squad_scripted`) ставится в очередь и через ≤1 с удаляется, если
  посторонний; плюс полный обход после загрузки и раз в минуту.
- Не трогаем: отряды режима, сюжетные (`get_object_story_id` у отряда или участника — Волк, Фанат,
  торговцы, механики), компаньонов (`axr_companions.companion_squads`). NPC вне отрядов не трогаются.
- Риск: удаление сюжетных-но-без-story_id отрядов из заданий (задания в режиме всё равно выключаем, этап 1).
- Включение на существующем сейве необратимо опустошает Зону в нём.
- **Проверено в игре (2026-12-17):** `zch enable` на Кордоне → первый обход `removed=345 kept=149
  (story=116, story member=33)`, повторный `zch silence` → `removed=0`. Обход идёт по всем уровням
  (A-Life общий), удалены и охрана баз других уровней (`*_guard_squad`, `*_mlr_squad`) — для режима
  не важно, хайдауты и энкаунтеры наши. Ошибок от скрипта нет. Ожидание 10+ минут без респауна
  и выброса отдельно не проверялось.

## 0.8. Перенос ящиков между уровнями (реализация: `zch_stash.script`)

- **Главный риск — данные по id предмета.** Состояние деталей оружия и брони (`item_parts`) лежит не в
  предмете, а в `get_state().se_object[id].parts`. Пересоздание предмета (подход Ironman Roguelite)
  его теряет. Из включённых модов GAMMA по id ещё хранят: лазеры (`zzz_bas_laser_control`), сроки порчи
  мяса (`meat_spoiling`), метки прицелов 3DSS — некритично.
- **Способ A — `move`:** `alife():teleport_object` (Modded Exes, обёртка `TeleportObject`) переносит
  сам ящик; предметы — его дети и не трогаются, id те же, всё сохраняется. Ожидание: дети в A-Life
  следуют за родителем (как инвентарь NPC). **Проверить в игре.**
- **Способ B — `copy`:** `utils_stpk.get_*_data` → `alife_create(..., box.id, false)` → `set_*_data` →
  `register`, плюс копия `se_object[old_id]` на новый id (так же делает штатный `alife_clone_weapon`).
  Поля как в Ironman: состояние, апгрейды, визуал, флаги, custom_data; у оружия патроны в магазине,
  тип патронов, аддоны; у патронов — остаток.
- **Первая проверка в игре (2026-12-17) — неудачно:** `move` ящика в сети на другой уровень сломал
  следующую смену уровня (`[PHCommander level.add_call] fatal error in callback`, переход не случился),
  а обход предметов этого ящика упал внутри `alife():object` → вылет. Вывод: **ящик в сети не
  телепортировать**. Теперь такой перенос ставится в очередь (в сейве) и выполняется, когда ящик
  вне сети — сразу после загрузки другого уровня. Для ящика в сети предметы берутся через
  `iterate_inventory_box`, без обхода всех id.
- **Вторая проверка (2026-12-18) — тоже неудачно**, хотя ящик уже не телепортировался (перенос в очереди):
  смена уровня снова сорвалась с той же ошибкой, а обход всех id снова упал на `alife():object`.
  Общее у обеих проверок — `copy` (предметы созданы в ящике **вне сети на другом уровне**).
  Гипотеза: такие предметы ломают сохранение (а смена уровня сохраняет игру) и обход объектов.
  «Краш» — окно фатальной ошибки Lua из GAMMA (`callbacks_gameobject`: tempsave + LuaFatalErrorUI).
- Что изменено: убраны `copy` и обход всех id; сериализация проверяется **на месте** — те же предметы
  пересоздаются в том же ящике в сети (`roundtrip`), одной командой `zch test stash` (итог на экране,
  затем сейв `zch_stash_test` — заодно проверяет, что сохранение не сломано). Перенос ящика между
  уровнями (`move` из очереди) пока не проверен — отдельным шагом после этого.
- **Третья проверка (2026-12-18):** `zch test stash` (пересоздание на месте) → **FATAL ERROR** сразу после
  создания ящика, на пересоздании предметов. Вывод: **запись данных предмета через `utils_stpk.set_*`
  (способ Ironman Roguelite) в этой сборке ломает объекты** — это и была причина всех трёх сбоев.
  Ironman Roguelite в GAMMA выключен, так что этот путь сборка не использует. Способ B убран совсем.
- Теперь `zch test stash` проверяет способ A одной командой: рюкзак с АК-74/патронами/аптечкой
  (штатный `alife_create_item`, как тайники Anomaly) → отпечатки → перенос ящика в очередь и переход на
  Свалку → после загрузки ящик переносится к игроку → сравнение, итог на экране.
- **Итог (2026-12-18): работает.** `zch test stash` в игре — рюкзак перенесён на Свалку, на экране `OK`
  (лог не записывался — итог со слов автора). Решение для режима: ящики хайдаута переезжают целиком
  (`zch_stash.move`, очередь до ухода ящика из сети), предметы не пересоздаются.
- Флаг «переход идёт» залипал после сорванной смены уровня; теперь снимается через 15 с.
- Логи: штатный `printf` подставляет только `%s` — `%d` выводился как есть. `zch_main.log` теперь
  форматирует сам; тестовые заглушки `printf` ведут себя как штатный.
- `! CSciptEntity [inv_backpack]: cannot access class member Alive!` при открытии ящика — ошибка мода
  «452- Interaction Dot Marks» (зовёт `alive` у ящика), безвредна, бывает и со штатными рюкзаками.
- Ящик — штатный рюкзак-тайник `inv_backpack`. Отладка: `zch stash new|list|dump|move|copy`; `dump`
  пишет «отпечаток» каждого предмета (секция, состояние, апгрейды, магазин, аддоны, детали) — сравниваем
  до и после.

## Обновление GAMMA

`stalker-gamma update apply` перезаписывает `profiles/G.A.M.M.A/modlist.txt` и `ModOrganizer.ini`:
пропадают строка нашего мода и ярлык dbg (2026-12-18). Симлинк мода остаётся. Вернуть: `tools/mo2_setup.sh`
(при закрытом MO2; повторный запуск ничего не дублирует).

## Шаг 0.10 — окно, портал, задание (2026-12-18, прототип)

- **Данные энкаунтеров:** `configs/zch/encounters_escape.ltx` (из `docs/escape_spots.txt`),
  чтение — `zch_encounters.script`. Сторона точки высадки считается от смарта: 0° = +z = север.
- **Портал** (`zch_portal.script`): частицы `anomaly2\teleport_idle` + зацикленный звук
  `anomaly\teleport_idle` в точке, вход — игрок ближе 1,5 м (проверка раз в 200 мс), звук
  `anomaly\teleport_work_2` → портал закрыт → `zch_travel.travel`. Метка на карте — служебный
  `space_restrictor` (так же делает Dynamic Anomalies Overhaul). Эффекты в сейв не пишутся,
  после загрузки запускаются заново.
- **Место портала — постоянное в хайдауте** (решение автора 2026-12-18): `[hideout] portal` в
  `encounters_escape.ltx`, а если не задано — автовыбор на сетке NPC в 10–14 м от центра хайдаута
  (первая подходящая точка по кругу с севера), запоминается в сейве.
- **Центр хайдаута — костёр Фаната** (решение автора 2026-12-18; там же старт игры, Сидорович,
  техник, ящики): костры смарта берутся из `db.campfire_table_by_smart_names[смарт]` (заполняет
  `bind_campfire`, только для костров в сети), из них — ближайший к Фанату (`esc_2_12_stalker_fanat`,
  story id). Поэтому точку портала можно выбрать, только когда игрок у деревни.
- **Задание** (`zch_task.script`, `configs/misc/task/tm_zch.ltx`): штатное `zch_clear_task`, файлы
  `tm_*.ltx` движок подключает сам. Заголовок/описание/цель — свои `task_functor.zch_task_*`, поэтому
  смена энкаунтера до входа не пересоздаёт задание. Цель: портал → после входа смарт энкаунтера.
  Закрытие — `task_manager:set_task_completed/failed` (forced_status).
- **Окно** (`zch_ui.script`, `configs/ui/zch_encounters.xml`): `CUIScriptWnd`, кнопки-шаблоны
  `ui_button_ordinary` на фоне `ui_inGame2_message_box`. Тексты — `configs/text/{rus,eng}/st_zch.xml`
  (rus — в cp1251). Открытие пока командой `zch ui`; клавиша — в MCM (шаг 1.11).
- **Проверка в игре (2026-12-18):** окно, задание, вход и телепорт работают. Найдено по логу:
  портал встал у ног игрока (вершина сетки «4 м впереди» оказалась рядом с игроком) и сработал в ту же
  секунду; окно приняло успешное открытие за ошибку и не закрылось. Исправлено: портал не ближе 3 м
  к игроку (иначе точка без привязки к сетке) и «взводится», только когда игрок отошёл; проверка
  результата в окне.

## Шаг 0.11 — Сидорович, техник, торговля, выживание (2026-12-18, по файлам игры)

- **Сидорович** (`esc_m_trader`, секция `m_trader`, `configs/creatures/m_person.ltx`): класс
  `AI_TRD_S` — особый торговец, не сталкер. Не ходит, логика — `mob_trader` с анимациями за столом
  (`desk_idle`, `diagonal_idle_short`), модель `stalker_trader_1`. Перенести к костру можно только
  телепортом сервера, но он будет «сидеть за столом» в воздухе. **Вывод: Сидоровича к костру не
  выводим.** Варианты — в вопросе автору (итог шага).
- **Техник Кордона** (`esc_smart_terrain_5_7_loner_mechanic_stalker`, story id, класс — обычный
  сталкер `stalker_strong`): переносим — телепорт вне сети + своя логика «стоять на месте у костра»
  (как `zch ai post`, шаг 0.6). Рядом с ним верстак `esc_awr_tiski_01` (физобъект, `bind_awr`,
  доступ по инфопоршню `awr_<техник>_access`) — переносится так же, `TeleportObject`.
- **Апгрейды по тирам:** `inventory_upgrades.get_global_precondition_functor` — тир апгрейда по
  секции, доступ при инфопоршне `<техник>_upgrade_tier_N` (N = 1..3, их дают за наборы
  инструментов). Ограничение по зоне: обернуть эту функцию — при активном режиме тир выше
  разрешённого зоной → 2 («недоступно»). Файлы GAMMA не трогаем.
- **Торговля:** `trade_manager.trade_init(npc, cfg)` / `update(npc)`; файл торговли задаёт
  `buy_condition`, `sell_condition`, `buy_supplies` (condlist). GAMMA переопределяет
  `trade_stalker_sidorovich.ltx` (G.A.M.M.A. Economy). **Способ:** при активном режиме для торговца
  хайдаута подменять конфиг целиком на свой (`items\trade\zch_trader_t<тир>.ltx`) обёрткой над
  `trade_manager.update` — правку файлов GAMMA и DLTX-копию длинных condlist'ов не делаем.
- **Жажда и сон:** `actor_status_thirst` / `actor_status_sleep` (переопределены G.A.M.M.A. UI /
  Sleep Balance) — у обоих есть `toggle_feature(false)`, этим же выключает их настройка сложности
  («thirst», «sleep» в `game_difficulties`). В режиме — вызвать после загрузки (на первом
  `actor_on_update`, чтобы не зависеть от порядка колбэков `on_game_load`).
- **Голод:** сытость — движковая (`satiety_v` в `actor.ltx`), значение `db.actor.satiety` можно
  присваивать. В режиме — держать 1 (раз в несколько секунд).

## Шаг 0.12 — совместимость (2026-12-18, по файлам)

Итог — таблица §5.5 в спецификации. Детали:
- **Порядок загрузки обёрток меню:** скрипты грузятся по алфавиту, поэтому обёртки
  `ui_mm_faction_select.UINewGame.Main_Controls` идут так: `souslike_gamemode_injector_mcm` (добавляет
  `ck_soulslike_mode`) → `ui_mm_faction_select_oleh_mcm` («No Extra Gamemode Options», сдвигает контролы,
  лишние уводит на +9999 по X) → наш `zch_*`. Свою галочку ставим относительно `ck_soulslike_mode`.
  Образец инъекции — `souslike_gamemode_injector_mcm.script` (XML-шаблон, `Register`, `AddCallback`,
  `OnStartGame` пишет флаг в `axr_main.config`).
- **Soulslike включён:** `IsSoulslikeMode()` = флаг `character_creation.new_game_soulslike_mode` в
  `axr_main.config` или `get_state().enable_soulslike_mode`.
- **Loot Claim Remade:** вся логика в `grok_loot_claim.script` (оригинальные `npc_loot_claim` пустые).
  Колбэк регистрируется ссылкой на функцию — подмена функции модуля после регистрации не сработает,
  нужно Unregister/Register.
- **Squad Filler:** `actor_on_update` раз в игровые сутки → `xcvb_add_member(squad)` для оффлайн-отрядов
  с `sim_squad` в секции и < 2 бойцов, шанс 70 %. Глобальная функция модуля — обёртка работает.
- В `modlist.txt` концы строк CRLF (учитывать в скриптах, `mo2_setup.sh` это уже делает).

## Шаг 1.1 — проверка в игре (2026-12-18)

- **Главное меню грузит только `*_mcm.script`** (MCM перебирает их до старта игры). Обёртки меню
  «Новая игра» живут в `zch_gamemode_injector_mcm.script`; без суффикса галочки нет.
- Блок режимов меню: `templ_options` 180 px в прокрутке 160 px — отсюда полоса прокрутки; ужимаем.
- Старт у края деревни: центр хайдаута выбирался, пока NPC-ориентир был не в сети (брался костёр,
  ближайший к центру смарта). Теперь центр — только костёр у Фаната (`esc_2_12_stalker_fanat`),
  ждём, пока он в сети. Волк — другой NPC и другой костёр.
- Стартовый набор GAMMA лежит в рюкзаке, не в слотах: надеваем всё со слотом после выдачи комплекта.
- «Тишина» оставляла сюжетные отряды, в т. ч. военных Южного блокпоста — они напали. Теперь сюжетные,
  но враждебные игроку (`is_factions_enemies(player_id, фракция игрока)` или мутанты), удаляются.

- Старт новой игры: меню пишет `character_creation.new_game_map`, на первом апдейте
  `ui_mm_faction_select` делает `ChangeLevel` в точку секции `plugins\new_game_start_locations.ltx`.
  Своя секция `[zch_fanat_fire]` добавлена через DLTX (`mod_new_game_start_locations_zch.ltx`) и не
  вписана в `stalker_start_locations` — в обычном списке карт её нет. Игрок сразу у костра Фаната,
  второй перенос с затемнением не нужен (остался запасным, если точка далеко от костра).

## Шаг 1.2 — сохранения

- Все кнопки сохранения (F5 `level_input.action_quick_save`, «Сохранить» и F6 в меню
  `ui_main_menu`) шлют `on_before_save_input(flags, type, text)`; `flags.ret = true` отменяет. Моды
  GAMMA эти файлы не переопределяют.
- Скриптовые сейвы идут через `exec_console_cmd("save <имя>")`: колбэк `on_console_execute` приходит
  **после** записи — отменить нельзя, только удалить (`ui_load_dialog.delete_save_game`). Так же
  делает Soulslike (удаляет все сейвы своего забега, кроме последнего).
- `axr_main.config:w_value(s, k)` без значения пишет пустую строку; `save()` пишет файл сразу.

## Шаг 1.3 — чистый мир

- DXML в GAMMA: `dxml_core.script` сам грузит все `modxml_*.script` и зовёт их `on_xml_read()`;
  в колбэке `on_xml_read(xml_file_name, xml_obj)` — `xml_obj:query("dialog[id=…]")`,
  `xml_obj:insertFromXMLString(str, el, pos)`. Так добавлено предусловие к диалогам заданий.
- Диалог «Есть работа?» — `dm_ordered_task_dialog(2)` (у торговцев и сюжетных) и
  `dm_sim_ordered_task_dialog(2)` (у обычных сталкеров) в `gameplay\dialogs.xml`.

## Логи

- Лог движка `ANOMALY/appdata/logs/xray_steamuser.log` обнуляется при каждом запуске игры, но до
  следующего запуска лежит на диске — его можно прочитать после выхода, `tools/log.sh` запускать
  не обязательно.
- Свой лог мода `appdata/logs/zch.log` (с 2026-12-18): все строки `[zch]` со временем, дописывается между
  запусками, каждая строка сразу на диске (переживает вылет). Больше 2 МБ — в `zch.prev.log`.
  Ошибки движка и чужих скриптов туда не попадают — они только в логе движка.

## Кодировка

Движок выводит строки (консоль отладки, сообщения, лог) в **cp1251**, а скрипты мода — в UTF-8.
Кириллица в строковых литералах превращается в кракозябры (проверено в 0.3).
- В коде: только ASCII-строки (лог и отладка — по-английски). Комментарии могут быть русскими.
- Тексты для игрока — через `configs/text/{rus,eng}/*.xml` и `game.translate_string`.
- `tools/check.sh` падает, если в строках скриптов есть кириллица.

## Отладка

- MO2: ярлык `Anomaly (DX11-AVX) dbg` (аргумент `-dbg`). В Steam: `"moshortcut://:Anomaly (DX11-AVX) dbg"`.
- F7 — отладочное меню; в его командной строке работают команды `zch ...` (`zch_debug.script`).

## Наблюдения из лога

- `Failed to load script a_faction_prices / mags_patches / zz_ui_inventory_better_stats_bars` — ошибки
  сборки GAMMA, не наши. Иметь в виду на этапе экономики (цены) и при работе с магазинами.
- `! error in stalker [sim_default_stalker_0], profile [sim_default_stalker_0_default_0] with visual
  [actors\stalker_neutral\stalker_neutral_1]` — сотни строк после загрузки Кордона. Пишет движок при выходе
  в онлайн сталкеров A-Life (одиночки); мы никого не спавнили, значит не наше. Проверить в 0.5: появляется ли
  та же ошибка для отрядов, которые спавним мы, и не ломает ли она им визуал/профиль.
