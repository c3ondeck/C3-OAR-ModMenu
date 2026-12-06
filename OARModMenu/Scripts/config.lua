-- Settings for the C3 mod menu for One Armed Robber.
-- Class paths come from the game's own files. Press F9 in a heist to list them in scout.txt.
return {
  AutoLaunchMenu = true,  -- open the C3 window when the game starts
  FlySpeed = 1200.0,      -- base fly speed, multiplied by the F4 speed step
  SpawnDistance = 150.0,  -- how far in front of you valuables appear

  -- Full class paths of the pickup blueprints, e.g.
  --   "/Game/Blueprints/Loot/BP_GoldBar.BP_GoldBar_C"
  -- Several per kind is fine; one is picked at random.
  Valuables = {
    Gold = { "/Game/BP/Items/Valuables/Goldbar.Goldbar_C" },
    Cash = { "/Game/BP/Items/Valuables/Money_base.Money_base_C" },
    Jewellery = {
      "/Game/BP/Items/Valuables/Jewelry/DiamondRing.DiamondRing_C",
      "/Game/BP/Items/Valuables/Jewelry/Jewelry_Watch.Jewelry_Watch_C",
      "/Game/BP/Items/Valuables/Jewelry/Jewelry_bracelets.Jewelry_bracelets_C",
      "/Game/BP/Items/Valuables/Jewelry/Jewelry_necklace_01.Jewelry_necklace_01_C",
      "/Game/BP/Items/Valuables/Jewelry/Jewelry_necklace_02.Jewelry_necklace_02_C",
    },
  },

  -- Other things the menu can spawn.
  Extras = {
    JewelleryStand = { "/Game/BP/Items/JewelryStand.JewelryStand_C" },
    BatteringRam   = { "/Game/BP/Items/Tools/BreachTools/Tool_BatteringRam.Tool_BatteringRam_C" },
    Keycard        = { "/Game/BP/Hacking/Item_Keycard.Item_Keycard_C" },
    DuffelBag      = { "/Game/BP/Items/Duffelbag.Duffelbag_C" },
    WeaponBag      = { "/Game/BP/Player/WeaponBag.WeaponBag_C" },
  },

  -- Make It Rain
  RainCount = 40,          -- how many items fall
  RainIntervalMs = 80,     -- time between drops
  RainRadius = 600.0,      -- spread around you
  RainHeight = 700.0,      -- drop height above you

  MidasMaxSize = 250.0,    -- Midas Touch ignores anything bigger than this (half-size, cm)
  YeetUp = 2500.0,         -- launch speed upward
  YeetSideways = 600.0,    -- random sideways push
  MoonGravity = 0.2,       -- gravity multiplier
  MoonJump = 1.6,          -- jump height multiplier

  -- Rapid fire finds the fire-rate settings on this gun class by name.
  GunClass = "GunBase_C",
  -- To pin exact settings instead, list them here, e.g.
  --   { Class = "GunBase_C", Property = "FireRate", Value = 0.02 },
  RapidFire = {},

  -- Words the scout looks for in class and property names.
  -- Classes whose every property (and value on a live instance) the scout writes out.
  ScoutDeepClasses = { "GunBase_C", "Money_base_C", "Goldbar_C", "PickupItem_base_C" },

  ScoutValuableWords = { "gold", "cash", "money", "jewel", "valuable", "loot", "diamond", "ring", "necklace", "watch", "bag", "pickup", "item" },
  ScoutNpcWords      = { "npc", "police", "cop", "guard", "civilian", "swat", "ai_", "enemy", "hostage", "dog", "prop", "car", "vehicle", "explos", "c4", "drill", "safe", "vault", "door", "alarm", "camera" },
  ScoutWeaponWords   = { "weapon", "gun", "pistol", "rifle", "shotgun", "smg", "firearm" },
  ScoutFireWords     = { "rate", "fire", "delay", "cooldown", "interval", "rpm", "shot", "ammo", "recoil", "spread" },
}
