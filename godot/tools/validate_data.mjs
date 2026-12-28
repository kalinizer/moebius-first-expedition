#!/usr/bin/env node
// validate_data.mjs — dependency-free validator for godot/data/*.json.
//
// Core (required, strict): skills.json, engravings.json, facilities.json, floors_1_20.json
// Optional catalogs (validated when present, [SKIP] when absent):
//   zones_21_100.json, gifts.json, injuries.json, rival_masters.json,
//   catastrophes.json, codex_entries.json, iselle_lines.json
//
// Usage:
//   node godot/tools/validate_data.mjs [--data-dir <dir>]
// Default data dir: <repo-root>/godot/data (repo root = two levels above this script).
// Exits 0 when every executed check passes, 1 otherwise.

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const SCRIPT_DIR = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(SCRIPT_DIR, "..", "..");
const DEFAULT_DATA_DIR = path.join(REPO_ROOT, "godot", "data");

const CORE_FILES = ["skills.json", "engravings.json", "facilities.json", "floors_1_20.json"];
const OPTIONAL_FILES = [
  "zones_21_100.json",
  "gifts.json",
  "injuries.json",
  "rival_masters.json",
  "catastrophes.json",
  "codex_entries.json",
  "iselle_lines.json",
];

const MISSION_MODES = ["Annihilation", "Siege", "Escort", "Infiltration", "Boss"];
const REGULAR_MODES = ["Annihilation", "Siege", "Escort", "Infiltration"];

// CitadelState.MATERIAL_KEYS plus the alias used by the SWARM_PACK T1 brief.
const MATERIAL_IDS = [
  "lower_fire_stone",
  "lower_water_stone",
  "lower_wind_stone",
  "lower_attribute_stone",
  "attribute_stone",
  "drake_scale",
  "tonic",
];

const REQUIRED_FACILITY_IDS = [
  "summoning_plaza",
  "rookie_barracks",
  "training_yard",
  "memorial_archive",
  "mess_hall",
  "smithy",
  "woodworking_alchemy",
  "composition_altar",
  "synthesis_chamber",
  "vanguard_quarters",
  "sparring_arena",
  "tactical_post",
  "promotion_chamber",
  "gifting_pavilion",
  "crack_of_time_space",
];

const REQUIRED_RECIPE_IDS = [
  "sword_shield_technique",
  "intermediate_sword_technique",
  "exceed",
  "gale_sniping",
  "advanced_magical_formula",
  "pierce_point_mastery",
  "phantom_step",
  "dragon_slayer",
];

const CORE_BOSS_FLOORS = [3, 5, 10, 15, 20];
const CORE_F1_F2_MODE = "Annihilation";

const ZONE_SPEC = [
  { zone_index: 3, name: "Frozen Bastion", from: 21, to: 30, hazard_tag: "blizzard" },
  { zone_index: 4, name: "Cinder Foundry", from: 31, to: 40, hazard_tag: "magma" },
  { zone_index: 5, name: "Clockwork Labyrinth", from: 41, to: 50, hazard_tag: "shifting_walls" },
  { zone_index: 6, name: "Abyssal Mire", from: 51, to: 60, hazard_tag: "abyssal_pressure" },
  { zone_index: 7, name: "Skyward Sanctum", from: 61, to: 70, hazard_tag: "narrow_bridges" },
  { zone_index: 8, name: "Blood Coliseum", from: 71, to: 80, hazard_tag: "crowd_frenzy" },
  { zone_index: 9, name: "Void Fracture", from: 81, to: 90, hazard_tag: "reality_warp" },
  { zone_index: 10, name: "Moebius Throne", from: 91, to: 100, hazard_tag: "celestial_guardians" },
];

const CONTRACT_GIFTS = {
  ration_cask: { cost: 200, currency: "gold", loyalty: 4, stress: -8, personality: "Glutton" },
  drill_oil: { cost: 450, currency: "gold", loyalty: 8, stress: -6, personality: "Martial" },
  ledger_kit: { cost: 800, currency: "gold", loyalty: 12, stress: -10, personality: "Scholarly" },
  field_clasp: { cost: 80, currency: "gems", loyalty: 16, stress: -14, personality: "Pragmatic" },
};

const CANONICAL_INJURIES = [
  "Fractured Rib",
  "Maimed Sword-Arm",
  "Mana Burn",
  "Concussion",
  "Deep Laceration",
  "Sprained Knee",
];

const CATASTROPHE_NAMES = [
  "Abyssal Rift",
  "Dragon Civil War",
  "Eternal Blizzard",
  "Clockwork Plague",
  "Mana Drought",
  "Celestial Harvest",
];

const CODEX_CATEGORIES = {
  world_chronicle: { exact: 10 },
  engraving_decipher: { min: 8 },
  moebius_intercept: { exact: 8 },
  floor_tablet: { exact: 10 },
  tower_bestiary: { exact: 8 },
};

const ISELLE_ALERT_KEYS = [
  "low_housing",
  "hunger",
  "high_stress",
  "boss_floor",
  "promotion_success",
  "promotion_death",
  "levy",
  "synthesis",
  "memorial",
  "ecg_blackout",
];

// ---------------------------------------------------------------------------
// Harness
// ---------------------------------------------------------------------------

const counts = { pass: 0, fail: 0, skip: 0 };
const presentFiles = { core: [], optional: [] };
const skippedFiles = [];

function pass(group, message) {
  counts.pass += 1;
  console.log(`[PASS] ${group}: ${message}`);
}

function fail(group, message) {
  counts.fail += 1;
  console.log(`[FAIL] ${group}: ${message}`);
}

function skip(group, message) {
  counts.skip += 1;
  console.log(`[SKIP] ${group}: ${message}`);
}

function check(group, errors, okMessage) {
  if (!errors || errors.length === 0) {
    pass(group, okMessage);
  } else {
    const shown = errors.slice(0, 8).join("; ");
    const extra = errors.length > 8 ? `; ... +${errors.length - 8} more` : "";
    fail(group, `${errors.length} issue(s): ${shown}${extra}`);
  }
}

// ---------------------------------------------------------------------------
// Primitive guards
// ---------------------------------------------------------------------------

const isObj = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const isStr = (v) => typeof v === "string" && v.trim().length > 0;
const isNum = (v) => typeof v === "number" && Number.isFinite(v);
const isInt = (v) => typeof v === "number" && Number.isInteger(v);
const isBool = (v) => typeof v === "boolean";
const isSnake = (v) => typeof v === "string" && /^[a-z][a-z0-9_]*$/.test(v);
const isHexColor = (v) => typeof v === "string" && /^#([0-9a-fA-F]{3}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/.test(v);
const has = (obj, key) => isObj(obj) && Object.prototype.hasOwnProperty.call(obj, key);

function requireFields(obj, fields, where, errors) {
  for (const field of fields) {
    if (!has(obj, field)) errors.push(`${where}: missing field "${field}"`);
  }
}

// ---------------------------------------------------------------------------
// Shared shape validators
// ---------------------------------------------------------------------------

function validateMonsterTemplate(id, t, where, errors) {
  if (!isSnake(id)) errors.push(`${where}: invalid template id "${id}"`);
  if (!isObj(t)) {
    errors.push(`${where}: template must be an object`);
    return;
  }
  for (const field of ["name", "kind"]) {
    if (!isStr(t[field])) errors.push(`${where}: ${field} must be a non-empty string`);
  }
  for (const field of ["max_hp", "attack", "speed", "attack_range", "attack_interval"]) {
    if (!isNum(t[field]) || t[field] <= 0) errors.push(`${where}: ${field} must be a number > 0`);
  }
  for (const field of ["defense", "xp", "gold"]) {
    if (!isNum(t[field]) || t[field] < 0) errors.push(`${where}: ${field} must be a number >= 0`);
  }
  if (!isInt(t.star) || t.star < 1 || t.star > 6) errors.push(`${where}: star must be an integer in 1..6`);
  for (const flag of ["boss", "cleave", "poison", "dragon"]) {
    if (has(t, flag) && !isBool(t[flag])) errors.push(`${where}: optional flag "${flag}" must be a boolean`);
  }
  if (t.kind === "boss" && t.boss !== true) errors.push(`${where}: kind "boss" requires "boss": true`);
}

function normalizeTemplateList(raw) {
  if (isObj(raw)) {
    return { map: raw, errors: [] };
  }
  if (Array.isArray(raw)) {
    const map = {};
    const errors = [];
    raw.forEach((t, i) => {
      if (!isObj(t)) {
        errors.push(`monster_templates[${i}] must be an object`);
        return;
      }
      if (!isStr(t.id)) {
        errors.push(`monster_templates[${i}] must carry a string "id"`);
        return;
      }
      if (has(map, t.id)) errors.push(`duplicate monster template id "${t.id}"`);
      map[t.id] = t;
    });
    return { map, errors };
  }
  return { map: null, errors: ["monster_templates must be an object map (id -> template) or an array of templates with id"] };
}

function validateRewards(rewards, where, errors) {
  if (!isObj(rewards)) {
    errors.push(`${where}: rewards must be an object`);
    return null;
  }
  for (const key of ["gold", "xp"]) {
    if (!isInt(rewards[key]) || rewards[key] <= 0) errors.push(`${where}: rewards.${key} must be a positive integer`);
  }
  if (!isInt(rewards.gems) || rewards.gems < 0) errors.push(`${where}: rewards.gems must be a non-negative integer`);
  return rewards;
}

function validateDrops(drops, where, errors) {
  if (!Array.isArray(drops)) {
    errors.push(`${where}: drops must be an array`);
    return;
  }
  if (drops.length === 0) errors.push(`${where}: drops must not be empty`);
  drops.forEach((drop, i) => {
    if (!isObj(drop)) {
      errors.push(`${where}: drops[${i}] must be an object`);
      return;
    }
    if (!MATERIAL_IDS.includes(drop.item)) {
      errors.push(`${where}: drops[${i}].item "${drop.item}" is not a citadel material id`);
    }
    if (!isNum(drop.chance) || drop.chance <= 0 || drop.chance > 1) {
      errors.push(`${where}: drops[${i}].chance must be in (0, 1]`);
    }
  });
}

function validateEnemies(enemies, templateMap, where, errors) {
  if (!Array.isArray(enemies) || enemies.length === 0) {
    errors.push(`${where}: enemies must be a non-empty array`);
    return;
  }
  enemies.forEach((enemy, i) => {
    if (!isObj(enemy)) {
      errors.push(`${where}: enemies[${i}] must be an object`);
      return;
    }
    if (!isStr(enemy.template)) {
      errors.push(`${where}: enemies[${i}].template must be a non-empty string`);
    } else if (templateMap && !has(templateMap, enemy.template)) {
      errors.push(`${where}: enemies[${i}].template "${enemy.template}" is not a declared monster template`);
    }
    if (!isInt(enemy.count) || enemy.count < 1) {
      errors.push(`${where}: enemies[${i}].count must be a positive integer`);
    }
  });
}

function enemyEntry(enemies, templateId) {
  if (!Array.isArray(enemies)) return null;
  return enemies.find((e) => isObj(e) && e.template === templateId) || null;
}

function totalEnemyCount(enemies) {
  if (!Array.isArray(enemies)) return 0;
  return enemies.reduce((sum, e) => sum + (isObj(e) && isInt(e.count) ? e.count : 0), 0);
}

// ---------------------------------------------------------------------------
// Core: skills.json
// ---------------------------------------------------------------------------

function validateSkills(data) {
  const G = "skills.json";
  if (!isObj(data)) {
    fail(G, "root must be a JSON object");
    return;
  }
  const headerErrors = [];
  if (!isInt(data.version) || data.version < 1) headerErrors.push("version must be a positive integer");
  if (!Array.isArray(data.skills)) headerErrors.push("skills must be an array");
  if (!Array.isArray(data.recipes)) headerErrors.push("recipes must be an array");
  check(G, headerErrors, "root object has version and skills[]/recipes[] arrays");
  if (!Array.isArray(data.skills) || !Array.isArray(data.recipes)) return;

  const skills = data.skills;
  const recipes = data.recipes;
  const allSkillIds = new Map(); // id -> skill
  const skillErrors = [];
  const baseSkills = [];

  skills.forEach((s, i) => {
    if (!isObj(s)) {
      skillErrors.push(`skills[${i}] must be an object`);
      return;
    }
    requireFields(s, ["id", "name", "kind", "max_level", "description"], `skills[${i}]`, skillErrors);
    if (!isSnake(s.id)) skillErrors.push(`skills[${i}]: id must be snake_case`);
    if (has(allSkillIds, s.id)) skillErrors.push(`duplicate skill id "${s.id}"`);
    allSkillIds.set(s.id, s);
    if (!isStr(s.name)) skillErrors.push(`skill "${s.id}": name must be a non-empty string`);
    if (!["base", "fused", "achievement"].includes(s.kind)) skillErrors.push(`skill "${s.id}": kind must be base|fused|achievement`);
    if (!isInt(s.max_level) || s.max_level < 1) skillErrors.push(`skill "${s.id}": max_level must be a positive integer`);
    if (!isStr(s.description)) skillErrors.push(`skill "${s.id}": description must be a non-empty string`);
    if (s.kind === "base") baseSkills.push(s);
  });

  const counters = new Map();
  baseSkills.forEach((s) => {
    if (!isStr(s.counter)) skillErrors.push(`base skill "${s.id}": counter must be a non-empty string`);
    else if (counters.has(s.counter)) skillErrors.push(`base skill "${s.id}": counter "${s.counter}" already used by "${counters.get(s.counter)}"`);
    else counters.set(s.counter, s.id);
    if (!isInt(s.uses_per_level) || s.uses_per_level < 1) {
      skillErrors.push(`base skill "${s.id}": uses_per_level must be a positive integer`);
    }
  });
  if (baseSkills.length !== 15) skillErrors.push(`expected exactly 15 base skills, found ${baseSkills.length}`);
  const nonBase = skills.filter((s) => isObj(s) && s.kind !== "base");
  if (nonBase.length < 8) skillErrors.push(`expected at least 8 fused/achievement skills, found ${nonBase.length}`);
  check(G, skillErrors, `skills[] valid: ${baseSkills.length} base, ${nonBase.length} fused/achievement, ids and counters unique`);

  // Recipes: fields, ordering, references.
  const recipeFieldErrors = [];
  const recipeOrderErrors = [];
  const recipeIds = new Set();
  const declaredRecipeIds = [];
  const nonBaseIds = new Set(nonBase.map((s) => s.id));

  recipes.forEach((r, i) => {
    if (!isObj(r)) {
      recipeFieldErrors.push(`recipes[${i}] must be an object`);
      return;
    }
    requireFields(r, ["id", "name", "kind", "requirements", "trigger", "effects", "grants", "description"], `recipes[${i}]`, recipeFieldErrors);
    if (!isSnake(r.id)) recipeFieldErrors.push(`recipes[${i}]: id must be snake_case`);
    if (recipeIds.has(r.id)) recipeFieldErrors.push(`duplicate recipe id "${r.id}"`);
    if (isStr(r.id)) recipeIds.add(r.id);
    if (isStr(r.id) && !allSkillIds.has(r.id)) recipeFieldErrors.push(`recipe "${r.id}" has no matching entry in skills[]`);
    if (isStr(r.id) && allSkillIds.has(r.id)) declaredRecipeIds.push(r.id);
    if (!isStr(r.name)) recipeFieldErrors.push(`recipe "${r.id}": name must be a non-empty string`);
    if (!["fused", "achievement"].includes(r.kind)) recipeFieldErrors.push(`recipe "${r.id}": kind must be fused|achievement`);
    if (isStr(r.id) && allSkillIds.has(r.id) && allSkillIds.get(r.id).kind !== r.kind) {
      recipeFieldErrors.push(`recipe "${r.id}": kind differs from skills[] entry`);
    }
    if (!isObj(r.requirements) || Object.keys(r.requirements).length === 0) {
      recipeFieldErrors.push(`recipe "${r.id}": requirements must be a non-empty object`);
    }
    if (!isObj(r.trigger) || !isStr(r.trigger.counter) || !isInt(r.trigger.min) || r.trigger.min < 0) {
      recipeFieldErrors.push(`recipe "${r.id}": trigger must be {counter: string, min: integer >= 0}`);
    }
    if (!isObj(r.effects) || Object.keys(r.effects).length === 0) {
      recipeFieldErrors.push(`recipe "${r.id}": effects must be a non-empty object`);
    } else {
      for (const [k, v] of Object.entries(r.effects)) {
        if (!isNum(v)) recipeFieldErrors.push(`recipe "${r.id}": effects.${k} must be a finite number`);
      }
    }
    if (!isStr(r.grants)) recipeFieldErrors.push(`recipe "${r.id}": grants must be a non-empty string`);
    if (!isStr(r.description)) recipeFieldErrors.push(`recipe "${r.id}": description must be a non-empty string`);
  });

  if (recipes.length < 8) recipeFieldErrors.push(`expected at least 8 recipes, found ${recipes.length}`);
  for (const id of REQUIRED_RECIPE_IDS) {
    if (!recipeIds.has(id)) recipeFieldErrors.push(`required recipe "${id}" is missing`);
  }
  check(G, recipeFieldErrors, `recipes[] valid: ${recipes.length} recipes, fields/effects/triggers well-formed`);

  // Ordering: every requirement must resolve to a base skill or an EARLIER recipe id.
  const seen = new Set(baseSkills.map((s) => s.id));
  recipes.forEach((r, i) => {
    if (!isObj(r) || !isStr(r.id)) return;
    if (!isObj(r.requirements)) {
      seen.add(r.id);
      return;
    }
    for (const [reqId, level] of Object.entries(r.requirements)) {
      if (reqId === r.id) {
        recipeOrderErrors.push(`recipe "${r.id}" (index ${i}) requires itself`);
      } else if (!seen.has(reqId)) {
        const later = recipeIds.has(reqId);
        recipeOrderErrors.push(
          later
            ? `recipe "${r.id}" (index ${i}) requires "${reqId}", which is only declared by a later recipe`
            : `recipe "${r.id}" (index ${i}) requires unknown skill "${reqId}"`,
        );
      }
      if (!isInt(level) || level < 1) {
        recipeOrderErrors.push(`recipe "${r.id}": requirement "${reqId}" level must be a positive integer`);
      } else {
        const reqSkill = allSkillIds.get(reqId);
        if (reqSkill && isInt(reqSkill.max_level) && level > reqSkill.max_level) {
          recipeOrderErrors.push(`recipe "${r.id}": requirement "${reqId}" level ${level} exceeds max_level ${reqSkill.max_level}`);
        }
      }
    }
    seen.add(r.id);
  });
  for (const id of nonBaseIds) {
    if (!recipeIds.has(id)) recipeOrderErrors.push(`fused/achievement skill "${id}" has no unlock recipe`);
  }
  for (const id of recipeIds) {
    if (!nonBaseIds.has(id)) recipeOrderErrors.push(`recipe "${id}" does not correspond to a declared fused/achievement skill`);
  }
  check(G, recipeOrderErrors, "every recipe requirement resolves to a base skill or an earlier recipe; recipes <-> skills[] are 1:1 in order");
}

// ---------------------------------------------------------------------------
// Core: engravings.json
// ---------------------------------------------------------------------------

function validateEngravings(data) {
  const G = "engravings.json";
  if (!isObj(data)) {
    fail(G, "root must be a JSON object");
    return;
  }
  const headerErrors = [];
  if (!isInt(data.version) || data.version < 1) headerErrors.push("version must be a positive integer");
  if (!Array.isArray(data.engravings)) headerErrors.push("engravings must be an array");
  check(G, headerErrors, "root object has version and engravings[]");
  if (!Array.isArray(data.engravings)) return;

  const errors = [];
  const ids = new Set();
  data.engravings.forEach((e, i) => {
    const where = isStr(e && e.id) ? `engraving "${e.id}"` : `engravings[${i}]`;
    if (!isObj(e)) {
      errors.push(`engravings[${i}] must be an object`);
      return;
    }
    requireFields(e, ["id", "name", "grade", "trigger_tags", "effects", "description"], where, errors);
    if (!isSnake(e.id)) errors.push(`${where}: id must be snake_case`);
    if (ids.has(e.id)) errors.push(`duplicate engraving id "${e.id}"`);
    if (isStr(e.id)) ids.add(e.id);
    if (!isStr(e.name)) errors.push(`${where}: name must be a non-empty string`);
    if (!["S", "A", "B", "C"].includes(e.grade)) errors.push(`${where}: grade must be S|A|B|C`);
    if (!Array.isArray(e.trigger_tags) || e.trigger_tags.length === 0) {
      errors.push(`${where}: trigger_tags must be a non-empty array`);
    } else {
      const seenTags = new Set();
      for (const tag of e.trigger_tags) {
        if (!isStr(tag)) errors.push(`${where}: trigger_tags entries must be non-empty strings`);
        else if (seenTags.has(tag)) errors.push(`${where}: duplicate trigger tag "${tag}"`);
        seenTags.add(tag);
      }
    }
    if (!isObj(e.effects) || Object.keys(e.effects).length === 0) {
      errors.push(`${where}: effects must be a non-empty object`);
    } else {
      for (const [k, v] of Object.entries(e.effects)) {
        if (!isNum(v)) errors.push(`${where}: effects.${k} must be a finite number`);
      }
    }
    if (!isStr(e.description)) errors.push(`${where}: description must be a non-empty string`);
  });
  if (data.engravings.length < 8) errors.push(`expected at least 8 engravings, found ${data.engravings.length}`);
  check(G, errors, `engravings[] valid: ${data.engravings.length} unique engravings with grades, trigger_tags and numeric effects`);
}

// ---------------------------------------------------------------------------
// Core: facilities.json
// ---------------------------------------------------------------------------

function validateFacilities(data) {
  const G = "facilities.json";
  if (!isObj(data)) {
    fail(G, "root must be a JSON object");
    return;
  }
  const headerErrors = [];
  if (!isInt(data.version) || data.version < 1) headerErrors.push("version must be a positive integer");
  if (!isObj(data.terrace_names)) {
    headerErrors.push("terrace_names must be an object");
  } else {
    for (const key of ["1", "2", "3", "4"]) {
      if (!isStr(data.terrace_names[key])) headerErrors.push(`terrace_names["${key}"] must be a non-empty string`);
    }
  }
  if (!Array.isArray(data.facilities)) headerErrors.push("facilities must be an array");
  check(G, headerErrors, "root object has version and terrace_names 1..4");
  if (!Array.isArray(data.facilities)) return;

  const errors = [];
  const ids = new Set();
  const terraceKeys = isObj(data.terrace_names)
    ? Object.keys(data.terrace_names).filter((k) => isStr(data.terrace_names[k]))
    : [];

  data.facilities.forEach((f, i) => {
    const where = isStr(f && f.id) ? `facility "${f.id}"` : `facilities[${i}]`;
    if (!isObj(f)) {
      errors.push(`facilities[${i}] must be an object`);
      return;
    }
    requireFields(
      f,
      [
        "id",
        "name",
        "terrace",
        "starter_built",
        "build_cost",
        "upgrade_cost_base",
        "max_level",
        "prototype_max_level",
        "description",
        "effects",
      ],
      where,
      errors,
    );
    if (!isSnake(f.id)) errors.push(`${where}: id must be snake_case`);
    if (ids.has(f.id)) errors.push(`duplicate facility id "${f.id}"`);
    if (isStr(f.id)) ids.add(f.id);
    if (!isStr(f.name)) errors.push(`${where}: name must be a non-empty string`);
    if (!isInt(f.terrace) || f.terrace < 1 || f.terrace > 4) errors.push(`${where}: terrace must be an integer 1..4`);
    else if (!terraceKeys.includes(String(f.terrace))) errors.push(`${where}: terrace ${f.terrace} missing from terrace_names`);
    if (!isBool(f.starter_built)) errors.push(`${where}: starter_built must be a boolean`);
    if (!isInt(f.build_cost) || f.build_cost < 0) errors.push(`${where}: build_cost must be an integer >= 0`);
    if (!isInt(f.upgrade_cost_base) || f.upgrade_cost_base <= 0) errors.push(`${where}: upgrade_cost_base must be a positive integer`);
    if (!isInt(f.max_level) || f.max_level < 1) errors.push(`${where}: max_level must be a positive integer`);
    if (!isInt(f.prototype_max_level) || f.prototype_max_level < 0) {
      errors.push(`${where}: prototype_max_level must be an integer >= 0`);
    }
    if (isInt(f.max_level) && isInt(f.prototype_max_level) && f.prototype_max_level > f.max_level) {
      errors.push(`${where}: prototype_max_level ${f.prototype_max_level} exceeds max_level ${f.max_level}`);
    }
    if (f.starter_built === true) {
      if (f.build_cost !== 0) errors.push(`${where}: starter_built halls must have build_cost 0`);
      if (isInt(f.prototype_max_level) && f.prototype_max_level < 1) {
        errors.push(`${where}: starter_built halls need prototype_max_level >= 1`);
      }
    }
    if (f.starter_built === false && f.expansion_only !== true) {
      if (isInt(f.build_cost) && f.build_cost <= 0) errors.push(`${where}: non-starter, non-expansion halls need build_cost > 0`);
    }
    if (has(f, "expansion_only") && !isBool(f.expansion_only)) errors.push(`${where}: expansion_only must be a boolean`);
    if (has(f, "requires_master_level") && (!isInt(f.requires_master_level) || f.requires_master_level < 1)) {
      errors.push(`${where}: requires_master_level must be a positive integer`);
    }
    if (has(f, "capacity_by_level")) {
      if (!Array.isArray(f.capacity_by_level)) {
        errors.push(`${where}: capacity_by_level must be an array`);
      } else {
        if (isInt(f.prototype_max_level) && f.prototype_max_level > 0 && f.capacity_by_level.length !== f.prototype_max_level) {
          errors.push(`${where}: capacity_by_level length ${f.capacity_by_level.length} != prototype_max_level ${f.prototype_max_level}`);
        }
        let prev = -1;
        f.capacity_by_level.forEach((v, idx) => {
          if (!isInt(v) || v <= 0) errors.push(`${where}: capacity_by_level[${idx}] must be a positive integer`);
          else if (v <= prev) errors.push(`${where}: capacity_by_level must be strictly increasing`);
          if (isInt(v)) prev = v;
        });
      }
    }
    if (!isStr(f.description)) errors.push(`${where}: description must be a non-empty string`);
    if (!isObj(f.effects) || Object.keys(f.effects).length === 0) errors.push(`${where}: effects must be a non-empty object`);
    if (f.id === "crack_of_time_space") {
      if (f.expansion_only !== true) errors.push(`${where}: crack_of_time_space must be expansion_only`);
      if (f.prototype_max_level !== 0) errors.push(`${where}: crack_of_time_space must have prototype_max_level 0`);
    }
  });

  if (data.facilities.length < REQUIRED_FACILITY_IDS.length) {
    errors.push(`expected at least ${REQUIRED_FACILITY_IDS.length} facilities, found ${data.facilities.length}`);
  }
  for (const reqId of REQUIRED_FACILITY_IDS) {
    if (!ids.has(reqId)) errors.push(`required facility "${reqId}" is missing`);
  }
  check(G, errors, `facilities[] valid: ${data.facilities.length} halls, unique ids, terraces/costs/caps consistent, all contract facility ids present`);
}

// ---------------------------------------------------------------------------
// Core: floors_1_20.json
// ---------------------------------------------------------------------------

function validateCoreFloors(data, ctx) {
  const G = "floors_1_20.json";
  if (!isObj(data)) {
    fail(G, "root must be a JSON object");
    return;
  }
  const headerErrors = [];
  if (!isInt(data.version) || data.version < 1) headerErrors.push("version must be a positive integer");
  if (!isObj(data.monsters)) headerErrors.push("monsters must be an object map");
  if (!Array.isArray(data.floors)) headerErrors.push("floors must be an array");
  check(G, headerErrors, "root object has version, monsters{} and floors[]");
  if (!isObj(data.monsters) || !Array.isArray(data.floors)) return;
  if (isObj(data.monsters)) ctx.coreMonsters = data.monsters;

  // Monster templates
  const monsterErrors = [];
  const monsterIds = Object.keys(data.monsters);
  if (monsterIds.length < 10) monsterErrors.push(`expected at least 10 monster templates, found ${monsterIds.length}`);
  for (const id of monsterIds) {
    validateMonsterTemplate(id, data.monsters[id], `monster "${id}"`, monsterErrors);
  }
  if (!has(data.monsters, "hobgoblin_chieftain")) monsterErrors.push('required monster template "hobgoblin_chieftain" is missing');
  check(G, monsterErrors, `monsters{} valid: ${monsterIds.length} templates with stats and optional boss/cleave/poison/dragon flags`);

  const floors = data.floors;
  const shapeErrors = [];
  const enemyErrors = [];
  const bossErrors = [];
  const rewardErrors = [];
  const seenFloors = new Map();

  if (floors.length !== 20) shapeErrors.push(`expected exactly 20 floors, found ${floors.length}`);

  floors.forEach((floor, idx) => {
    const num = isObj(floor) && isInt(floor.floor_number) ? floor.floor_number : null;
    const where = num !== null ? `floor ${num}` : `floors[${idx}]`;
    if (!isObj(floor)) {
      shapeErrors.push(`floors[${idx}] must be an object`);
      return;
    }
    requireFields(
      floor,
      [
        "floor_number",
        "title",
        "zone",
        "biome",
        "mission_mode",
        "hazard_tag",
        "time_limit_sec",
        "room_count",
        "enemies",
        "rewards",
        "drops",
      ],
      where,
      shapeErrors,
    );
    if (!isInt(floor.floor_number) || floor.floor_number < 1 || floor.floor_number > 20) {
      shapeErrors.push(`${where}: floor_number must be an integer 1..20`);
    } else if (seenFloors.has(floor.floor_number)) {
      shapeErrors.push(`${where}: duplicate floor_number ${floor.floor_number}`);
    } else {
      seenFloors.set(floor.floor_number, floor);
    }
    for (const field of ["title", "zone", "biome", "hazard_tag"]) {
      if (!isStr(floor[field])) shapeErrors.push(`${where}: ${field} must be a non-empty string`);
    }
    if (!MISSION_MODES.includes(floor.mission_mode)) {
      shapeErrors.push(`${where}: mission_mode "${floor.mission_mode}" not in ${MISSION_MODES.join("|")}`);
    }
    if (!isInt(floor.time_limit_sec) || floor.time_limit_sec < 150 || floor.time_limit_sec > 240) {
      shapeErrors.push(`${where}: time_limit_sec must be an integer in 150..240`);
    }
    if (!isInt(floor.room_count) || floor.room_count < 1) shapeErrors.push(`${where}: room_count must be a positive integer`);

    validateEnemies(floor.enemies, data.monsters, where, enemyErrors);
    const rewards = validateRewards(floor.rewards, where, rewardErrors);
    validateDrops(floor.drops, where, rewardErrors);

    const bossFieldPresent = has(floor, "boss") && floor.boss !== null && floor.boss !== undefined && floor.boss !== "";
    if (floor.mission_mode === "Boss") {
      if (!isStr(floor.boss)) {
        bossErrors.push(`${where}: Boss floor must set "boss" to a template id`);
      } else {
        const template = data.monsters[floor.boss];
        if (!isObj(template)) bossErrors.push(`${where}: boss "${floor.boss}" is not a declared monster template`);
        else if (template.boss !== true) bossErrors.push(`${where}: boss template "${floor.boss}" lacks "boss": true`);
        const entry = enemyEntry(floor.enemies, floor.boss);
        if (!entry) bossErrors.push(`${where}: boss "${floor.boss}" is not listed in enemies[]`);
        else if (entry.count !== 1) bossErrors.push(`${where}: boss "${floor.boss}" count must be 1, found ${entry.count}`);
      }
      if (rewards && !(rewards.gems > 0)) bossErrors.push(`${where}: Boss floor should award gems`);
    } else if (bossFieldPresent) {
      bossErrors.push(`${where}: non-Boss floor must not set "boss"`);
    }
  });

  for (let n = 1; n <= 20; n += 1) {
    if (!seenFloors.has(n)) shapeErrors.push(`floor ${n} is missing (floors must cover 1..20 exactly once)`);
  }
  check(G, shapeErrors, "floors[] valid: 20 unique floors covering 1..20, fields/modes/timers well-formed");
  check(G, enemyErrors, "every floor enemy references a declared monster template with a positive count");
  check(G, bossErrors, `boss rules hold: boss floors ${CORE_BOSS_FLOORS.join("/")}, boss template flagged + listed once`);

  const cadenceErrors = [];
  for (const bossFloor of CORE_BOSS_FLOORS) {
    const floor = seenFloors.get(bossFloor);
    if (!floor) {
      cadenceErrors.push(`floor ${bossFloor} is missing`);
      continue;
    }
    if (floor.mission_mode !== "Boss") cadenceErrors.push(`floor ${bossFloor} must be Boss, found "${floor.mission_mode}"`);
  }
  for (const [num, floor] of seenFloors) {
    if (!CORE_BOSS_FLOORS.includes(num) && floor.mission_mode === "Boss") {
      cadenceErrors.push(`floor ${num} is unexpectedly Boss (expected boss floors ${CORE_BOSS_FLOORS.join("/")})`);
    }
  }
  for (const early of [1, 2]) {
    const floor = seenFloors.get(early);
    if (floor && floor.mission_mode !== CORE_F1_F2_MODE) {
      cadenceErrors.push(`floor ${early} must be ${CORE_F1_F2_MODE}, found "${floor.mission_mode}"`);
    }
  }
  const floor3 = seenFloors.get(3);
  if (floor3) {
    if (floor3.boss !== "hobgoblin_chieftain") cadenceErrors.push(`floor 3 boss must be "hobgoblin_chieftain", found "${floor3.boss}"`);
    if (!enemyEntry(floor3.enemies, "hobgoblin_chieftain")) cadenceErrors.push("floor 3 must field hobgoblin_chieftain in enemies[]");
  }
  const floor20 = seenFloors.get(20);
  if (floor20) {
    const dragon = isObj(data.monsters[floor20.boss]) ? data.monsters[floor20.boss] : null;
    if (!dragon || dragon.boss !== true || dragon.dragon !== true) {
      cadenceErrors.push('floor 20 boss template must carry "boss": true and "dragon": true');
    }
  }
  check(G, cadenceErrors, "cadence holds: F1/F2 Annihilation, F3/F5/F10/F15/F20 Boss, F3 Chieftain, F20 dragon boss");
  check(G, rewardErrors, "rewards {gold,xp,gems} and drops [{item,chance}] valid; drop items use citadel material ids");
  ctx.coreFloorNumbers = floors.filter((f) => isObj(f) && isInt(f.floor_number)).map((f) => f.floor_number);
}

// ---------------------------------------------------------------------------
// Optional T1: zones_21_100.json
// ---------------------------------------------------------------------------

function validateZones(data, ctx) {
  const G = "zones_21_100.json";
  if (!isObj(data)) {
    fail(G, "root must be a JSON object");
    return;
  }
  const headerErrors = [];
  if (!isInt(data.version) || data.version < 1) headerErrors.push("version must be a positive integer");
  const tplInfo = normalizeTemplateList(data.monster_templates);
  if (tplInfo.errors.length) headerErrors.push(...tplInfo.errors);
  if (!Array.isArray(data.zones)) headerErrors.push("zones must be an array");
  check(
    G,
    headerErrors,
    `header valid (version, ${tplInfo.map ? Object.keys(tplInfo.map).length : 0} monster templates, ${
      Array.isArray(data.zones) ? data.zones.length : 0
    } zones)`,
  );
  if (!tplInfo.map || !Array.isArray(data.zones)) return;
  const templates = tplInfo.map;

  // Templates
  const templateErrors = [];
  const templateIds = Object.keys(templates);
  for (const id of templateIds) {
    validateMonsterTemplate(id, templates[id], `monster "${id}"`, templateErrors);
  }
  check(G, templateErrors, `monster_templates valid: ${templateIds.length} templates with stats and optional boss/cleave/dragon/poison flags`);

  // Zones
  const zoneErrors = [];
  const seenZoneIndexes = new Set();
  const seenZoneIds = new Set();
  if (data.zones.length !== 8) zoneErrors.push(`expected exactly 8 zones, found ${data.zones.length}`);

  const zoneFloorErrors = [];
  const floorShapeErrors = [];
  const enemyErrors = [];
  const bossErrors = [];
  const rewardErrors = [];
  const allZoneFloorNumbers = [];
  const zoneFloors = [];

  data.zones.forEach((zone, zi) => {
    const zWhere = isObj(zone) && isInt(zone.zone_index) ? `zone ${zone.zone_index}` : `zones[${zi}]`;
    if (!isObj(zone)) {
      zoneErrors.push(`zones[${zi}] must be an object`);
      return;
    }
    requireFields(
      zone,
      [
        "zone_index",
        "id",
        "name",
        "from",
        "to",
        "biome",
        "tint",
        "hazard_tag",
        "trash",
        "elite",
        "boss",
        "boss_title",
        "floors",
      ],
      zWhere,
      zoneErrors,
    );
    if (!isInt(zone.zone_index) || zone.zone_index < 3 || zone.zone_index > 10) {
      zoneErrors.push(`${zWhere}: zone_index must be an integer 3..10`);
    } else if (seenZoneIndexes.has(zone.zone_index)) {
      zoneErrors.push(`${zWhere}: duplicate zone_index ${zone.zone_index}`);
    } else {
      seenZoneIndexes.add(zone.zone_index);
    }
    if (!isSnake(zone.id)) zoneErrors.push(`${zWhere}: id must be snake_case`);
    else if (seenZoneIds.has(zone.id)) zoneErrors.push(`${zWhere}: duplicate zone id "${zone.id}"`);
    else seenZoneIds.add(zone.id);
    for (const field of ["name", "biome", "tint", "hazard_tag", "boss_title"]) {
      if (!isStr(zone[field])) zoneErrors.push(`${zWhere}: ${field} must be a non-empty string`);
    }

    const spec = ZONE_SPEC.find((s) => s.zone_index === zone.zone_index);
    if (spec) {
      if (zone.name !== spec.name) zoneErrors.push(`${zWhere}: name must be "${spec.name}", found "${zone.name}"`);
      if (zone.from !== spec.from || zone.to !== spec.to) {
        zoneErrors.push(`${zWhere}: range must be ${spec.from}..${spec.to}, found ${zone.from}..${zone.to}`);
      }
      if (zone.hazard_tag !== spec.hazard_tag) {
        zoneErrors.push(`${zWhere}: hazard_tag must be "${spec.hazard_tag}", found "${zone.hazard_tag}"`);
      }
    }

    const zoneRefs = new Set();
    if (!Array.isArray(zone.trash) || zone.trash.length < 2) {
      zoneErrors.push(`${zWhere}: trash must list at least 2 templates`);
    } else {
      const seenTrash = new Set();
      zone.trash.forEach((tid, ti) => {
        if (!isStr(tid) || !has(templates, tid)) {
          zoneErrors.push(`${zWhere}: trash[${ti}] "${tid}" is not a declared monster template`);
        } else {
          if (seenTrash.has(tid)) zoneErrors.push(`${zWhere}: duplicate trash template "${tid}"`);
          seenTrash.add(tid);
          zoneRefs.add(tid);
        }
      });
    }
    if (!isStr(zone.elite) || !has(templates, zone.elite)) {
      zoneErrors.push(`${zWhere}: elite "${zone.elite}" is not a declared monster template`);
    } else {
      zoneRefs.add(zone.elite);
    }
    if (!isStr(zone.boss) || !has(templates, zone.boss)) {
      zoneErrors.push(`${zWhere}: boss "${zone.boss}" is not a declared monster template`);
    } else {
      zoneRefs.add(zone.boss);
    }
    if (isStr(zone.elite) && zone.elite === zone.boss) zoneErrors.push(`${zWhere}: elite and boss must be different templates`);
    if (Array.isArray(zone.trash) && isStr(zone.elite) && zone.trash.includes(zone.elite)) {
      zoneErrors.push(`${zWhere}: elite template "${zone.elite}" must not also be listed as trash`);
    }

    if (!Array.isArray(zone.floors) || zone.floors.length !== 10) {
      zoneFloorErrors.push(`${zWhere}: floors must contain exactly 10 entries`);
      if (!Array.isArray(zone.floors)) return;
    }
    const expectedFrom = spec ? spec.from : null;
    const expectedTo = spec ? spec.to : null;
    const localNumbers = new Set();
    const floors = Array.isArray(zone.floors) ? zone.floors : [];

    floors.forEach((floor, fi) => {
      const num = isObj(floor) && isInt(floor.floor_number) ? floor.floor_number : null;
      const fWhere = num !== null ? `floor ${num}` : `${zWhere} floors[${fi}]`;
      if (!isObj(floor)) {
        floorShapeErrors.push(`${zWhere}: floors[${fi}] must be an object`);
        return;
      }
      requireFields(
        floor,
        ["floor_number", "title", "mission_mode", "hazard_tag", "time_limit_sec", "enemies", "rewards", "drops"],
        fWhere,
        floorShapeErrors,
      );
      if (!isInt(floor.floor_number) || floor.floor_number < 21 || floor.floor_number > 100) {
        floorShapeErrors.push(`${fWhere}: floor_number must be an integer 21..100`);
      } else {
        if (localNumbers.has(floor.floor_number)) floorShapeErrors.push(`${fWhere}: duplicate floor_number ${floor.floor_number} in zone`);
        localNumbers.add(floor.floor_number);
        allZoneFloorNumbers.push(floor.floor_number);
        if (expectedFrom !== null && (floor.floor_number < expectedFrom || floor.floor_number > expectedTo)) {
          zoneFloorErrors.push(`${fWhere}: floor_number outside zone range ${expectedFrom}..${expectedTo}`);
        }
      }
      if (!isStr(floor.title)) floorShapeErrors.push(`${fWhere}: title must be a non-empty string`);
      if (!MISSION_MODES.includes(floor.mission_mode)) {
        floorShapeErrors.push(`${fWhere}: mission_mode "${floor.mission_mode}" not in ${MISSION_MODES.join("|")}`);
      }
      if (!isStr(floor.hazard_tag)) floorShapeErrors.push(`${fWhere}: hazard_tag must be a non-empty string`);
      if (!isInt(floor.time_limit_sec) || floor.time_limit_sec < 150 || floor.time_limit_sec > 240) {
        floorShapeErrors.push(`${fWhere}: time_limit_sec must be an integer in 150..240`);
      }

      validateEnemies(floor.enemies, templates, fWhere, enemyErrors);
      if (Array.isArray(floor.enemies)) {
        floor.enemies.forEach((enemy, ei) => {
          if (isObj(enemy) && isStr(enemy.template) && !zoneRefs.has(enemy.template)) {
            enemyErrors.push(
              `${fWhere}: enemies[${ei}].template "${enemy.template}" is not listed in zone ${zone.zone_index}'s trash/elite/boss roster`,
            );
          }
        });
      }

      const mode = floor.mission_mode;
      const bossFieldPresent = has(floor, "boss") && floor.boss !== null && floor.boss !== undefined && floor.boss !== "";
      const isBossFloor = num !== null && num % 10 === 0;
      const isEliteFloor = num !== null && num % 10 === 5;
      const rewards = validateRewards(floor.rewards, fWhere, rewardErrors);
      validateDrops(floor.drops, fWhere, rewardErrors);

      if (isBossFloor) {
        if (mode !== "Boss") bossErrors.push(`${fWhere}: floor divisible by 10 must be Boss, found "${mode}"`);
        if (floor.boss !== zone.boss) bossErrors.push(`${fWhere}: boss must equal zone boss "${zone.boss}", found "${floor.boss}"`);
        const bossEntry = enemyEntry(floor.enemies, zone.boss);
        if (!bossEntry) bossErrors.push(`${fWhere}: zone boss "${zone.boss}" is not listed in enemies[]`);
        else if (bossEntry.count !== 1) bossErrors.push(`${fWhere}: zone boss count must be 1, found ${bossEntry.count}`);
        const escorts = totalEnemyCount(floor.enemies) - (bossEntry && isInt(bossEntry.count) ? bossEntry.count : 0);
        if (escorts < 2) bossErrors.push(`${fWhere}: boss floor must include at least 2 escorts, found ${escorts}`);
        if (rewards && (rewards.gems < 20 || rewards.gems > 40)) {
          bossErrors.push(`${fWhere}: boss floor gems must be in 20..40, found ${rewards.gems}`);
        }
        if (
          Array.isArray(floor.enemies) &&
          floor.enemies.some((e, ei) => isObj(e) && e.template === zone.boss && ei !== floor.enemies.findIndex((x) => isObj(x) && x.template === zone.boss))
        ) {
          bossErrors.push(`${fWhere}: zone boss template listed more than once in enemies[]`);
        }
      } else {
        if (bossFieldPresent) bossErrors.push(`${fWhere}: non-Boss floor must not set "boss"`);
        if (mode === "Boss") bossErrors.push(`${fWhere}: mission_mode Boss is only allowed on floors divisible by 10`);
        if (isEliteFloor) {
          if (!enemyEntry(floor.enemies, zone.elite)) {
            bossErrors.push(`${fWhere}: elite floor must include zone elite "${zone.elite}"`);
          }
          if (!REGULAR_MODES.includes(mode)) {
            bossErrors.push(`${fWhere}: elite floor must use a regular mission mode, found "${mode}"`);
          }
        } else if (!REGULAR_MODES.includes(mode)) {
          bossErrors.push(`${fWhere}: mission_mode must be one of ${REGULAR_MODES.join("|")}, found "${mode}"`);
        }
        // Optional convenience tag used by zones_21_100.json: "elite": "<zone elite id>" on x5 floors.
        if (has(floor, "elite") && floor.elite !== null && floor.elite !== undefined) {
          if (floor.elite !== zone.elite) {
            bossErrors.push(`${fWhere}: optional "elite" tag must equal zone elite "${zone.elite}", found "${floor.elite}"`);
          }
          if (!isEliteFloor) bossErrors.push(`${fWhere}: optional "elite" tag is only allowed on floors ending in 5`);
        }
      }

      zoneFloors.push({ zone_index: zone.zone_index, zone_boss: zone.boss, zone_elite: zone.elite, floor });
    });

    if (floors.length === 10 && expectedFrom !== null) {
      for (let n = expectedFrom; n <= expectedTo; n += 1) {
        if (!localNumbers.has(n)) zoneFloorErrors.push(`${zWhere}: missing floor ${n}`);
      }
    }
  });

  for (const spec of ZONE_SPEC) {
    if (!seenZoneIndexes.has(spec.zone_index)) zoneErrors.push(`zone_index ${spec.zone_index} (${spec.name}) is missing`);
  }
  check(G, zoneErrors, "zones[] valid: zone_index 3..10 with contract names/ranges/hazard tags, unique ids, >=2 trash + elite + boss resolving to templates");
  check(G, zoneFloorErrors, "each zone holds exactly 10 floors covering its from..to range exactly once");
  check(G, floorShapeErrors, "floor entries have required fields, valid mission modes, titles and time limits in 150..240 s");
  check(G, enemyErrors, "every floor enemy references a declared template from its zone's trash/elite/boss roster");
  check(G, bossErrors, "boss cadence holds: Boss iff floor % 10 == 0 (zone boss + >=2 escorts, gems 20..40); floor % 10 == 5 is elite-led; no boss field elsewhere");

  // Floors 21..100 coverage
  const coverageErrors = [];
  const seenAll = new Map();
  for (const n of allZoneFloorNumbers) seenAll.set(n, (seenAll.get(n) || 0) + 1);
  for (let n = 21; n <= 100; n += 1) {
    const c = seenAll.get(n) || 0;
    if (c === 0) coverageErrors.push(`floor ${n} missing`);
    else if (c > 1) coverageErrors.push(`floor ${n} appears ${c} times`);
  }
  check(G, coverageErrors, `floors 21..100 covered exactly once (${allZoneFloorNumbers.length} floor entries)`);

  // Floor 100 / zone 10 specifics
  const finalErrors = [];
  const floor100 = zoneFloors.find((z) => isObj(z.floor) && z.floor.floor_number === 100);
  if (!floor100) {
    finalErrors.push("floor 100 is missing");
  } else {
    if (floor100.zone_index !== 10) finalErrors.push(`floor 100 must belong to zone_index 10 (Moebius Throne), found ${floor100.zone_index}`);
    if (floor100.floor.mission_mode !== "Boss") finalErrors.push("floor 100 must be a Boss floor");
    if (floor100.floor.boss !== floor100.zone_boss) finalErrors.push("floor 100 boss must be the Moebius Throne zone boss");
    if (!isStr(floor100.floor.title)) finalErrors.push("floor 100 must have a title");
  }
  check(G, finalErrors, "floor 100 closes Moebius Throne as a Boss floor using the zone boss");

  const bossCadence = zoneFloors
    .filter((z) => isObj(z.floor) && z.floor.mission_mode === "Boss")
    .map((z) => z.floor.floor_number)
    .sort((a, b) => a - b);
  const expectedBosses = [30, 40, 50, 60, 70, 80, 90, 100];
  const cadenceDiff = [];
  for (const n of expectedBosses) if (!bossCadence.includes(n)) cadenceDiff.push(`floor ${n} is not Boss`);
  for (const n of bossCadence) if (!expectedBosses.includes(n)) cadenceDiff.push(`floor ${n} is Boss but should not be`);
  check(G, cadenceDiff, `boss floors 21..100 are exactly ${expectedBosses.join(", ")}`);

  ctx.zoneFloors = zoneFloors;
  ctx.zoneFloorNumbers = allZoneFloorNumbers;
}

// ---------------------------------------------------------------------------
// Cross-file: floors 1..100 coverage
// ---------------------------------------------------------------------------

function validateTowerCoverage(ctx) {
  const G = "floors_1_100";
  if (!ctx.zonesFilePresent) {
    skip(G, "zones_21_100.json not present — only the authored floors 1–20 were validated");
    return;
  }
  if (!Array.isArray(ctx.coreFloorNumbers) || !Array.isArray(ctx.zoneFloorNumbers)) {
    fail(G, "cannot verify floors 1–100 coverage because floors_1_20.json or zones_21_100.json failed to parse");
    return;
  }
  const errors = [];
  const seen = new Map();
  for (const n of [...ctx.coreFloorNumbers, ...ctx.zoneFloorNumbers]) seen.set(n, (seen.get(n) || 0) + 1);
  for (let n = 1; n <= 100; n += 1) {
    const c = seen.get(n) || 0;
    if (c === 0) errors.push(`floor ${n} missing`);
    else if (c > 1) errors.push(`floor ${n} appears ${c} times`);
  }
  for (const n of seen.keys()) {
    if (n < 1 || n > 100) errors.push(`floor ${n} is outside 1..100`);
  }
  check(G, errors, "floors 1..100 covered exactly once across floors_1_20.json + zones_21_100.json");
}

// ---------------------------------------------------------------------------
// Optional T2: gifts.json
// ---------------------------------------------------------------------------

function validateGifts(data) {
  const G = "gifts.json";
  if (!isObj(data)) {
    fail(G, "root must be a JSON object");
    return;
  }
  const headerErrors = [];
  if (!isInt(data.version) || data.version < 1) headerErrors.push("version must be a positive integer");
  if (!Array.isArray(data.gifts)) headerErrors.push("gifts must be an array");
  check(G, headerErrors, "root object has version and gifts[]");
  if (!Array.isArray(data.gifts)) return;

  const errors = [];
  const byId = new Map();
  data.gifts.forEach((gift, i) => {
    const where = isStr(gift && gift.id) ? `gift "${gift.id}"` : `gifts[${i}]`;
    if (!isObj(gift)) {
      errors.push(`gifts[${i}] must be an object`);
      return;
    }
    requireFields(gift, ["id", "name", "cost", "currency", "loyalty", "stress", "personality", "blurb"], where, errors);
    if (!isSnake(gift.id)) errors.push(`${where}: id must be snake_case`);
    if (byId.has(gift.id)) errors.push(`duplicate gift id "${gift.id}"`);
    else if (isStr(gift.id)) byId.set(gift.id, gift);
    if (!isStr(gift.name)) errors.push(`${where}: name must be a non-empty string`);
    if (!isInt(gift.cost) || gift.cost <= 0) errors.push(`${where}: cost must be a positive integer`);
    if (!["gold", "gems"].includes(gift.currency)) errors.push(`${where}: currency must be "gold" or "gems"`);
    if (!isNum(gift.loyalty)) errors.push(`${where}: loyalty must be a number`);
    if (!isNum(gift.stress)) errors.push(`${where}: stress must be a number`);
    if (!isStr(gift.personality)) errors.push(`${where}: personality must be a non-empty string`);
    if (!isStr(gift.blurb)) errors.push(`${where}: blurb must be a non-empty string`);
  });
  check(G, errors, `gifts[] valid: ${data.gifts.length} entries with id/name/cost/currency/loyalty/stress/personality/blurb`);

  const contractErrors = [];
  for (const [id, spec] of Object.entries(CONTRACT_GIFTS)) {
    const gift = byId.get(id);
    if (!gift) {
      contractErrors.push(`contract gift "${id}" is missing`);
      continue;
    }
    for (const field of ["cost", "currency", "loyalty", "stress", "personality"]) {
      if (gift[field] !== spec[field]) {
        contractErrors.push(`gift "${id}".${field} must be ${JSON.stringify(spec[field])}, found ${JSON.stringify(gift[field])}`);
      }
    }
  }
  const extras = [...byId.keys()].filter((id) => !has(CONTRACT_GIFTS, id));
  if (data.gifts.length !== 6) contractErrors.push(`expected exactly 6 gifts (4 contract + 2 originals), found ${data.gifts.length}`);
  if (extras.length !== 2) contractErrors.push(`expected exactly 2 original gifts, found ${extras.length}`);
  check(G, contractErrors, `contract gifts intact (ration_cask, drill_oil, ledger_kit, field_clasp with exact costs/currency/loyalty/stress/personality) + 2 originals: ${extras.join(", ")}`);
}

// ---------------------------------------------------------------------------
// Optional T2: injuries.json
// ---------------------------------------------------------------------------

function validateInjuries(data) {
  const G = "injuries.json";
  if (!isObj(data)) {
    fail(G, "root must be a JSON object");
    return;
  }
  const headerErrors = [];
  if (!isInt(data.version) || data.version < 1) headerErrors.push("version must be a positive integer");
  if (!Array.isArray(data.injuries)) headerErrors.push("injuries must be an array");
  check(G, headerErrors, "root object has version and injuries[]");
  if (!Array.isArray(data.injuries)) return;

  const errors = [];
  const ids = new Set();
  const names = new Set();
  data.injuries.forEach((inj, i) => {
    const where = isStr(inj && inj.id) ? `injury "${inj.id}"` : `injuries[${i}]`;
    if (!isObj(inj)) {
      errors.push(`injuries[${i}] must be an object`);
      return;
    }
    requireFields(inj, ["id", "name", "description", "hp_penalty", "heal_shifts", "combat_tags", "source_tags"], where, errors);
    if (!isSnake(inj.id)) errors.push(`${where}: id must be snake_case`);
    if (ids.has(inj.id)) errors.push(`duplicate injury id "${inj.id}"`);
    else if (isStr(inj.id)) ids.add(inj.id);
    if (!isStr(inj.name)) errors.push(`${where}: name must be a non-empty string`);
    else if (names.has(inj.name)) errors.push(`duplicate injury name "${inj.name}"`);
    else names.add(inj.name);
    if (!isStr(inj.description)) errors.push(`${where}: description must be a non-empty string`);
    if (!isNum(inj.hp_penalty) || inj.hp_penalty <= 0) errors.push(`${where}: hp_penalty must be a number > 0`);
    if (!isInt(inj.heal_shifts) || inj.heal_shifts < 1) errors.push(`${where}: heal_shifts must be a positive integer`);
    for (const field of ["combat_tags", "source_tags"]) {
      if (!Array.isArray(inj[field])) errors.push(`${where}: ${field} must be an array`);
      else inj[field].forEach((tag, ti) => {
        if (!isStr(tag)) errors.push(`${where}: ${field}[${ti}] must be a non-empty string`);
      });
    }
  });
  check(G, errors, `injuries[] valid: ${data.injuries.length} entries with id/name/description/hp_penalty/heal_shifts/tags`);

  const contractErrors = [];
  const firstSix = data.injuries.slice(0, 6).map((inj) => (isObj(inj) ? inj.name : undefined));
  CANONICAL_INJURIES.forEach((name, i) => {
    if (firstSix[i] !== name) contractErrors.push(`injuries[${i}].name must be "${name}", found ${JSON.stringify(firstSix[i])}`);
  });
  data.injuries.slice(0, 6).forEach((inj, i) => {
    if (isObj(inj) && inj.hp_penalty !== 14) {
      contractErrors.push(`canonical injury "${inj.name || i}" hp_penalty must be 14, found ${JSON.stringify(inj.hp_penalty)}`);
    }
  });
  if (data.injuries.length !== 8) contractErrors.push(`expected exactly 8 injuries (6 canonical + 2 originals), found ${data.injuries.length}`);
  check(G, contractErrors, `canonical six first in contract order (${CANONICAL_INJURIES.join(", ")}), hp_penalty 14, plus 2 originals`);
}

// ---------------------------------------------------------------------------
// Optional T2: rival_masters.json
// ---------------------------------------------------------------------------

function catalogEntries(raw, where, errors, expectedCount) {
  if (!Array.isArray(raw)) {
    errors.push(`${where} must be an array`);
    return { entries: [], identifiers: new Set(), refSet: new Set() };
  }
  if (raw.length !== expectedCount) errors.push(`${where} must contain exactly ${expectedCount} entries, found ${raw.length}`);
  const entries = [];
  const identifiers = new Set();
  const refSet = new Set();
  raw.forEach((entry, i) => {
    if (isStr(entry)) {
      entries.push({ key: entry, names: [entry] });
      if (identifiers.has(entry)) errors.push(`${where}[${i}]: duplicate entry "${entry}"`);
      identifiers.add(entry);
      refSet.add(entry);
      return;
    }
    if (isObj(entry)) {
      const keys = ["id", "name"].filter((k) => isStr(entry[k]));
      if (keys.length === 0) {
        errors.push(`${where}[${i}] must have a non-empty "id" or "name"`);
        return;
      }
      const primary = isStr(entry.id) ? entry.id : entry.name;
      if (identifiers.has(primary)) errors.push(`${where}[${i}]: duplicate entry "${primary}"`);
      identifiers.add(primary);
      for (const k of keys) refSet.add(entry[k]);
      entries.push({ key: primary, names: keys.map((k) => entry[k]) });
      return;
    }
    errors.push(`${where}[${i}] must be a string or an object with id/name`);
  });
  return { entries, identifiers, refSet };
}

function validateRivalMasters(data) {
  const G = "rival_masters.json";
  if (!isObj(data)) {
    fail(G, "root must be a JSON object");
    return;
  }
  const headerErrors = [];
  if (!isInt(data.version) || data.version < 1) headerErrors.push("version must be a positive integer");
  check(G, headerErrors, "root object has version");
  if (headerErrors.length) return;

  const catalogErrors = [];
  const doctrines = catalogEntries(data.doctrines, "doctrines", catalogErrors, 6);
  const emblems = catalogEntries(data.emblems, "emblems", catalogErrors, 8);
  check(G, catalogErrors, `doctrines[6] and emblems[8] present with unique identifiers (${doctrines.entries.length} doctrines, ${emblems.entries.length} emblems)`);

  const rivalErrors = [];
  if (!Array.isArray(data.rivals)) {
    rivalErrors.push("rivals must be an array");
  } else {
    if (data.rivals.length !== 24) rivalErrors.push(`rivals must contain exactly 24 entries, found ${data.rivals.length}`);
    const seenIds = new Set();
    const seenNames = new Set();
    const expectedIds = Array.from({ length: 24 }, (_, i) => `R${String(i + 1).padStart(2, "0")}`);
    data.rivals.forEach((rival, i) => {
      const where = isObj(rival) && isStr(rival.rival_id) ? `rival ${rival.rival_id}` : `rivals[${i}]`;
      if (!isObj(rival)) {
        rivalErrors.push(`rivals[${i}] must be an object`);
        return;
      }
      requireFields(rival, ["rival_id", "name", "emblem", "doctrine", "renown", "tagline"], where, rivalErrors);
      if (!isStr(rival.rival_id) || !/^R(0[1-9]|1[0-9]|2[0-4])$/.test(rival.rival_id)) {
        rivalErrors.push(`${where}: rival_id must match R01..R24`);
      } else if (seenIds.has(rival.rival_id)) {
        rivalErrors.push(`${where}: duplicate rival_id "${rival.rival_id}"`);
      } else {
        seenIds.add(rival.rival_id);
        if (expectedIds[i] !== rival.rival_id) {
          rivalErrors.push(`${where}: expected rivals[${i}].rival_id = "${expectedIds[i]}"`);
        }
      }
      if (!isStr(rival.name)) rivalErrors.push(`${where}: name must be a non-empty string`);
      else if (seenNames.has(rival.name)) rivalErrors.push(`${where}: duplicate rival name "${rival.name}"`);
      else seenNames.add(rival.name);
      if (!isStr(rival.emblem) || !emblems.refSet.has(rival.emblem)) {
        rivalErrors.push(`${where}: emblem "${rival.emblem}" does not resolve to an entry in emblems[]`);
      }
      if (!isStr(rival.doctrine) || !doctrines.refSet.has(rival.doctrine)) {
        rivalErrors.push(`${where}: doctrine "${rival.doctrine}" does not resolve to an entry in doctrines[]`);
      }
      if (!isInt(rival.renown) || rival.renown < 0) rivalErrors.push(`${where}: renown must be an integer >= 0`);
      if (!isStr(rival.tagline)) rivalErrors.push(`${where}: tagline must be a non-empty string`);
    });
    for (const id of expectedIds) {
      if (!seenIds.has(id)) rivalErrors.push(`rival "${id}" is missing`);
    }
  }
  check(G, rivalErrors, "rivals[24] valid: rival_id R01..R24 in order, unique names, emblem/doctrine refs resolve, renown int, tagline present");
}

// ---------------------------------------------------------------------------
// Optional T2: catastrophes.json
// ---------------------------------------------------------------------------

function validateCatastrophes(data) {
  const G = "catastrophes.json";
  if (!isObj(data)) {
    fail(G, "root must be a JSON object");
    return;
  }
  const headerErrors = [];
  if (!isInt(data.version) || data.version < 1) headerErrors.push("version must be a positive integer");
  check(G, headerErrors, "root object has version");
  if (headerErrors.length) return;

  const errors = [];
  const ids = new Set();
  const names = new Set();
  const catList = data.catastrophes;
  if (!Array.isArray(catList)) {
    errors.push("catastrophes must be an array");
  } else {
    if (catList.length !== 6) errors.push(`catastrophes must contain exactly 6 entries, found ${catList.length}`);
    catList.forEach((c, i) => {
      const where = isObj(c) && isStr(c.id) ? `catastrophe "${c.id}"` : `catastrophes[${i}]`;
      if (!isObj(c)) {
        errors.push(`catastrophes[${i}] must be an object`);
        return;
      }
      requireFields(c, ["id", "name", "description", "hazard_affinity", "stress_resist_bonus"], where, errors);
      if (!isStr(c.id)) errors.push(`${where}: id must be a non-empty string`);
      else if (ids.has(c.id)) errors.push(`duplicate catastrophe id "${c.id}"`);
      else ids.add(c.id);
      if (!isStr(c.name)) errors.push(`${where}: name must be a non-empty string`);
      else if (names.has(c.name)) errors.push(`duplicate catastrophe name "${c.name}"`);
      else names.add(c.name);
      if (!isStr(c.description)) errors.push(`${where}: description must be a non-empty string`);
      if (!isStr(c.hazard_affinity) && !(Array.isArray(c.hazard_affinity) && c.hazard_affinity.length > 0 && c.hazard_affinity.every(isStr))) {
        errors.push(`${where}: hazard_affinity must be a non-empty string or non-empty string array`);
      }
      if (!isNum(c.stress_resist_bonus) || Math.abs(c.stress_resist_bonus - 0.15) > 1e-9) {
        errors.push(`${where}: stress_resist_bonus must be 0.15, found ${JSON.stringify(c.stress_resist_bonus)}`);
      }
    });
    for (const name of CATASTROPHE_NAMES) {
      if (!names.has(name)) errors.push(`required catastrophe "${name}" is missing`);
    }
    for (const name of names) {
      if (!CATASTROPHE_NAMES.includes(name)) errors.push(`unexpected catastrophe name "${name}"`);
    }
  }
  check(G, errors, "catastrophes[6] valid: exact contract names, ids unique, hazard_affinity, stress_resist_bonus 0.15");

  const magicErrors = [];
  const checkSimpleList = (raw, where, exact, requireHex) => {
    if (!Array.isArray(raw)) {
      magicErrors.push(`${where} must be an array`);
      return;
    }
    if (raw.length !== exact) magicErrors.push(`${where} must contain exactly ${exact} entries, found ${raw.length}`);
    const seen = new Set();
    raw.forEach((entry, i) => {
      const w = isObj(entry) && isStr(entry.id) ? `${where} "${entry.id}"` : `${where}[${i}]`;
      if (!isObj(entry)) {
        magicErrors.push(`${where}[${i}] must be an object`);
        return;
      }
      requireFields(entry, requireHex ? ["id", "name", "hex"] : ["id", "name", "description"], w, magicErrors);
      if (!isStr(entry.id)) magicErrors.push(`${w}: id must be a non-empty string`);
      else if (seen.has(entry.id)) magicErrors.push(`duplicate id "${entry.id}" in ${where}`);
      else seen.add(entry.id);
      if (!isStr(entry.name)) magicErrors.push(`${w}: name must be a non-empty string`);
      if (requireHex) {
        if (!Array.isArray(entry.hex) || entry.hex.length < 4 || entry.hex.length > 6) {
          magicErrors.push(`${w}: hex must be an array of 4..6 colors`);
        } else if (!entry.hex.every(isHexColor)) {
          magicErrors.push(`${w}: hex colors must be #rgb/#rrggbb/#rrggbbaa strings`);
        }
      } else if (!isStr(entry.description)) {
        magicErrors.push(`${w}: description must be a non-empty string`);
      }
    });
  };
  checkSimpleList(data.magics, "magics", 6, false);
  checkSimpleList(data.pigments, "pigments", 6, true);
  check(G, magicErrors, "magics[6] have id/name/description; pigments[6] have id/name/hex[4..6 valid colors]");

  const factionErrors = [];
  if (!Array.isArray(data.factions)) {
    factionErrors.push("factions must be an array");
  } else {
    if (data.factions.length !== 3) factionErrors.push(`factions must contain exactly 3 entries, found ${data.factions.length}`);
    const seen = new Set();
    data.factions.forEach((f, i) => {
      const w = isObj(f) && isStr(f.id) ? `faction "${f.id}"` : `factions[${i}]`;
      if (!isObj(f)) {
        factionErrors.push(`factions[${i}] must be an object`);
        return;
      }
      requireFields(f, ["id", "name", "motto"], w, factionErrors);
      if (!isStr(f.id)) factionErrors.push(`${w}: id must be a non-empty string`);
      else if (seen.has(f.id)) factionErrors.push(`duplicate faction id "${f.id}"`);
      else seen.add(f.id);
      if (!isStr(f.name)) factionErrors.push(`${w}: name must be a non-empty string`);
      if (!isStr(f.motto)) factionErrors.push(`${w}: motto must be a non-empty string`);
    });
  }
  check(G, factionErrors, "factions[3] valid: id/name/motto, unique ids");
}

// ---------------------------------------------------------------------------
// Optional T3: codex_entries.json
// ---------------------------------------------------------------------------

function entryHaystack(entry) {
  let text = "";
  try {
    text = JSON.stringify(entry);
  } catch {
    text = "";
  }
  return text.toLowerCase();
}

function validateCodex(data, ctx) {
  const G = "codex_entries.json";
  if (!isObj(data)) {
    fail(G, "root must be a JSON object");
    return;
  }
  const headerErrors = [];
  if (!isInt(data.version) || data.version < 1) headerErrors.push("version must be a positive integer");
  if (!Array.isArray(data.entries)) headerErrors.push("entries must be an array");
  check(G, headerErrors, "root object has version and entries[]");
  if (!Array.isArray(data.entries)) return;
  const entries = data.entries;

  const errors = [];
  const ids = new Set();
  const byCategory = new Map();
  entries.forEach((entry, i) => {
    const where = isObj(entry) && isStr(entry.id) ? `entry "${entry.id}"` : `entries[${i}]`;
    if (!isObj(entry)) {
      errors.push(`entries[${i}] must be an object`);
      return;
    }
    requireFields(entry, ["id", "category", "title", "body", "source"], where, errors);
    for (const field of ["id", "category", "title", "body", "source"]) {
      if (!isStr(entry[field])) errors.push(`${where}: ${field} must be a non-empty string`);
    }
    if (isStr(entry.id)) {
      if (ids.has(entry.id)) errors.push(`duplicate codex entry id "${entry.id}"`);
      ids.add(entry.id);
    }
    if (isStr(entry.category)) {
      if (!has(CODEX_CATEGORIES, entry.category)) {
        errors.push(`${where}: unknown category "${entry.category}"`);
      } else {
        if (!byCategory.has(entry.category)) byCategory.set(entry.category, []);
        byCategory.get(entry.category).push(entry);
      }
    }
  });
  for (const [category, rule] of Object.entries(CODEX_CATEGORIES)) {
    const list = byCategory.get(category) || [];
    if (has(rule, "exact") && list.length !== rule.exact) {
      errors.push(`category "${category}" must have exactly ${rule.exact} entries, found ${list.length}`);
    }
    if (has(rule, "min") && list.length < rule.min) {
      errors.push(`category "${category}" must have at least ${rule.min} entries, found ${list.length}`);
    }
  }
  if (entries.length < 44) errors.push(`expected at least 44 codex entries, found ${entries.length}`);
  check(
    G,
    errors,
    `entries[] valid: ${entries.length} entries, unique ids, fields present, category counts ${
      Object.entries(CODEX_CATEGORIES)
        .map(([c, r]) => `${c}=${(byCategory.get(c) || []).length}`)
        .join(", ")
    }`,
  );

  // Engraving cross-references
  if (!ctx.engravingsFilePresent || !Array.isArray(ctx.engravings)) {
    skip(G, "engraving cross-ref skipped — core engravings.json unavailable");
  } else {
    const refErrors = [];
    const deciphers = byCategory.get("engraving_decipher") || [];
    const decipherHaystacks = deciphers.map(entryHaystack);
    if (deciphers.length < ctx.engravings.length) {
      refErrors.push(`engraving_decipher has ${deciphers.length} entries for ${ctx.engravings.length} engravings (need at least one per engraving)`);
    }
    for (const engraving of ctx.engravings) {
      if (!isObj(engraving) || !isStr(engraving.id)) continue;
      const id = engraving.id.toLowerCase();
      const name = isStr(engraving.name) ? engraving.name.toLowerCase() : null;
      let found = false;
      for (const hay of decipherHaystacks) {
        if (hay.includes(id) || (name && hay.includes(name))) {
          found = true;
          break;
        }
      }
      if (!found) refErrors.push(`no engraving_decipher entry references engraving "${engraving.id}" (id or name)`);
    }
    check(G, refErrors, `every engraving in engravings.json (${ctx.engravings.length}) is referenced by an engraving_decipher entry`);
  }

  // Floor-tablet decade coverage
  const tabletErrors = [];
  const tablets = byCategory.get("floor_tablet") || [];
  const tabletHaystacks = tablets.map(entryHaystack);
  const ordinals = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth"];
  for (let decade = 1; decade <= 10; decade += 1) {
    const from = (decade - 1) * 10 + 1;
    const to = decade * 10;
    const rangeRe = new RegExp(`(?:^|[^0-9])0?${from}\\s*(?:-|–|—|to|through|\\.\\.)\\s*0?${to}(?:[^0-9]|$)`);
    const decadeRe = new RegExp(`decade[\\s_-]*0?${decade}(?:[^0-9]|$)`);
    const ordinalRe = new RegExp(`\\b${ordinals[decade - 1]}\\s+decade\\b`);
    let found = false;
    for (const hay of tabletHaystacks) {
      if (hay.includes(`floors ${from}-${to}`) || rangeRe.test(hay) || decadeRe.test(hay) || ordinalRe.test(hay)) {
        found = true;
        break;
      }
    }
    if (!found) tabletErrors.push(`no floor_tablet entry covers floors ${from}–${to}`);
  }
  check(G, tabletErrors, `floor_tablet entries (${tablets.length}) cover all ten decades 1–10 … 91–100`);
}

// ---------------------------------------------------------------------------
// Optional T3: iselle_lines.json
// ---------------------------------------------------------------------------

function validateIselle(data) {
  const G = "iselle_lines.json";
  if (!isObj(data)) {
    fail(G, "root must be a JSON object");
    return;
  }
  const headerErrors = [];
  if (!isInt(data.version) || data.version < 1) headerErrors.push("version must be a positive integer");
  if (!Array.isArray(data.onboarding)) headerErrors.push("onboarding must be an array");
  if (!isObj(data.alerts)) headerErrors.push("alerts must be an object");
  check(G, headerErrors, "root object has version, onboarding[] and alerts{}");
  if (!Array.isArray(data.onboarding) || !isObj(data.alerts)) return;

  const onboardingErrors = [];
  if (data.onboarding.length !== 6) onboardingErrors.push(`onboarding must contain exactly 6 entries, found ${data.onboarding.length}`);
  const titles = new Set();
  data.onboarding.forEach((item, i) => {
    const where = `onboarding[${i}]`;
    if (!isObj(item)) {
      onboardingErrors.push(`${where} must be an object`);
      return;
    }
    requireFields(item, ["title", "body"], where, onboardingErrors);
    if (!isStr(item.title)) onboardingErrors.push(`${where}: title must be a non-empty string`);
    else if (titles.has(item.title)) onboardingErrors.push(`${where}: duplicate title "${item.title}"`);
    else titles.add(item.title);
    if (!isStr(item.body)) onboardingErrors.push(`${where}: body must be a non-empty string`);
  });
  check(G, onboardingErrors, `onboarding[6] valid: unique titles, non-empty titles/bodies`);

  const alertErrors = [];
  const placeholders = new Set();
  const collectPlaceholders = (text, where) => {
    if (typeof text !== "string") return;
    for (const match of text.matchAll(/\{([^{}]*)\}/g)) {
      const key = match[1].trim();
      if (!["hero", "count"].includes(key)) {
        alertErrors.push(`${where}: placeholder {${match[1]}} is not allowed (only {hero} and {count})`);
      } else {
        placeholders.add(key);
      }
    }
  };
  data.onboarding.forEach((item, i) => {
    if (isObj(item)) collectPlaceholders(item.body, `onboarding[${i}].body`);
  });
  for (const key of ISELLE_ALERT_KEYS) {
    if (!has(data.alerts, key)) {
      alertErrors.push(`alerts.${key} is missing`);
      continue;
    }
    const lines = data.alerts[key];
    if (!Array.isArray(lines)) {
      alertErrors.push(`alerts.${key} must be an array of 2..3 lines`);
      continue;
    }
    if (lines.length < 2 || lines.length > 3) {
      alertErrors.push(`alerts.${key} must contain 2..3 lines, found ${lines.length}`);
    }
    lines.forEach((line, li) => {
      if (!isStr(line)) alertErrors.push(`alerts.${key}[${li}] must be a non-empty string`);
      else collectPlaceholders(line, `alerts.${key}[${li}]`);
    });
  }
  check(G, alertErrors, `alerts valid: all ${ISELLE_ALERT_KEYS.length} keys present, each with 2–3 non-empty lines, placeholders limited to {hero}/{count}`);
}

// ---------------------------------------------------------------------------
// Load + run
// ---------------------------------------------------------------------------

function parseArgs(argv) {
  const result = { dataDir: DEFAULT_DATA_DIR, help: false };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--help" || arg === "-h") {
      result.help = true;
    } else if (arg === "--data-dir") {
      const value = argv[i + 1];
      if (!value) throw new Error("--data-dir requires a directory argument");
      result.dataDir = path.resolve(process.cwd(), value);
      i += 1;
    } else if (arg.startsWith("--data-dir=")) {
      const value = arg.slice("--data-dir=".length);
      if (!value) throw new Error("--data-dir requires a directory argument");
      result.dataDir = path.resolve(process.cwd(), value);
    } else {
      throw new Error(`unknown argument "${arg}"`);
    }
  }
  return result;
}

function loadJson(dataDir, fileName) {
  const fullPath = path.join(dataDir, fileName);
  if (!fs.existsSync(fullPath)) return { exists: false, data: null, error: null, fullPath };
  let raw;
  try {
    raw = fs.readFileSync(fullPath, "utf8");
  } catch (err) {
    return { exists: true, data: null, error: `cannot read file: ${err.message}`, fullPath };
  }
  try {
    return { exists: true, data: JSON.parse(raw), error: null, fullPath };
  } catch (err) {
    return { exists: true, data: null, error: `invalid JSON: ${err.message}`, fullPath };
  }
}

function main() {
  let args;
  try {
    args = parseArgs(process.argv.slice(2));
  } catch (err) {
    fail("cli", err.message);
    console.log("Summary: 0 passed, 1 failed, 0 skipped");
    process.exitCode = 1;
    return;
  }
  if (args.help) {
    console.log("Usage: node godot/tools/validate_data.mjs [--data-dir <dir>]");
    console.log(`Default --data-dir: ${DEFAULT_DATA_DIR}`);
    console.log("Validates core godot/data files (skills, engravings, facilities, floors_1_20) and optional catalogs when present.");
    return;
  }

  console.log(`validate_data: data-dir=${args.dataDir}`);
  const loaded = {};
  for (const file of [...CORE_FILES, ...OPTIONAL_FILES]) {
    loaded[file] = loadJson(args.dataDir, file);
  }

  const ctx = {
    engravingsFilePresent: false,
    engravings: null,
    coreMonsters: null,
    coreFloorNumbers: null,
    zonesFilePresent: false,
    zoneFloors: null,
    zoneFloorNumbers: null,
  };

  // Core files
  for (const file of CORE_FILES) {
    const entry = loaded[file];
    if (!entry.exists) {
      fail(file, `required core data file is missing (${entry.fullPath})`);
      continue;
    }
    presentFiles.core.push(file);
    if (entry.error) {
      fail(file, entry.error);
      continue;
    }
    if (file === "skills.json") validateSkills(entry.data);
    else if (file === "engravings.json") {
      validateEngravings(entry.data);
      if (isObj(entry.data) && Array.isArray(entry.data.engravings)) {
        ctx.engravingsFilePresent = true;
        ctx.engravings = entry.data.engravings;
      }
    } else if (file === "facilities.json") validateFacilities(entry.data);
    else if (file === "floors_1_20.json") validateCoreFloors(entry.data, ctx);
  }

  // Optional T1–T3 catalogs
  const optionalValidators = {
    "zones_21_100.json": (data) => {
      ctx.zonesFilePresent = true;
      validateZones(data, ctx);
    },
    "gifts.json": validateGifts,
    "injuries.json": validateInjuries,
    "rival_masters.json": validateRivalMasters,
    "catastrophes.json": validateCatastrophes,
    "codex_entries.json": (data) => validateCodex(data, ctx),
    "iselle_lines.json": validateIselle,
  };
  for (const file of OPTIONAL_FILES) {
    const entry = loaded[file];
    if (!entry.exists) {
      skippedFiles.push(file);
      skip(file, "optional catalog not present — skipped");
      continue;
    }
    presentFiles.optional.push(file);
    if (file === "zones_21_100.json") ctx.zonesFilePresent = true;
    if (entry.error) {
      fail(file, entry.error);
      continue;
    }
    optionalValidators[file](entry.data);
  }

  // Cross-file checks
  validateTowerCoverage(ctx);

  const optionalSkipped = OPTIONAL_FILES.filter((f) => skippedFiles.includes(f));
  console.log(
    `Summary: ${counts.pass} passed, ${counts.fail} failed, ${counts.skip} skipped; ` +
      `core files present ${presentFiles.core.length}/${CORE_FILES.length}; ` +
      `optional catalogs present ${presentFiles.optional.length}/${OPTIONAL_FILES.length}` +
      (optionalSkipped.length ? ` (skipped: ${optionalSkipped.join(", ")})` : ""),
  );
  if (counts.fail > 0) {
    console.log(`Result: FAIL (${counts.fail} failing check${counts.fail === 1 ? "" : "s"})`);
    process.exitCode = 1;
  } else {
    console.log("Result: PASS");
    process.exitCode = 0;
  }
}

main();
