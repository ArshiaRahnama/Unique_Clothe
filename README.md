<div align="center">

<img src="docs/banner.png" alt="Unique Clothe" width="100%">

<br>

**A modern clothing shop & wardrobe for FiveM — ESX and QBCore, multi-language, server-authoritative.**

[![License: AGPL v3](https://img.shields.io/badge/license-AGPL--3.0-blue.svg)](LICENSE)
![FiveM](https://img.shields.io/badge/FiveM-resource-orange)
![ESX](https://img.shields.io/badge/ESX-supported-green)
![QBCore](https://img.shields.io/badge/QBCore-supported-purple)
![Lua 5.4](https://img.shields.io/badge/Lua-5.4-2C2D72)
![Languages](https://img.shields.io/badge/languages-EN%20%7C%20FA-yellow)

<img src="docs/demo.gif" alt="Unique Clothe demo" width="720">

</div>

> The images in this README are rendered from the real interface code on top of a real fitting-room scene. Item pictures are placeholder artwork; in game you will see your own pictures (see [Item pictures](#item-pictures)).

---

## Features

- **Liquid-glass dark UI** — fast, animated, keyboard accessible, built in plain HTML/CSS/JS (no frameworks, no CDN).
- **ESX and QBCore** out of the box, with auto-detection. The same code also runs on classic *essentialmode*-based ESX servers.
- **Two storage modes** — clothes as real **inventory items**, or kept in the resource's own **database wardrobe** (no item registration needed, works with any inventory).
- **Wardrobe menu** (`/wardrobe`) to wear and take off everything you own, with live preview.
- **Multi-language** with one file per language. English and Persian included; right-to-left languages flip automatically.
- **Camera** with per-category focus (head, torso, legs, feet), smooth transitions, mouse-wheel zoom and drag-to-rotate.
- **Search, sorting and 2/3/4 column layouts**, remembered between visits. Thousands of items render smoothly thanks to chunked loading.
- **Cart, try-on and bank fallback** — buy several pieces at once; if cash is short the rest is taken from the bank.
- **Server-authoritative** — prices, distance to the shop, gender, ownership and purchase rate limits are all validated on the server. The client only asks.
- **Outfit packs** (inventory mode) — save several worn pieces into a single item and unpack them later.
- **Starter clothes** for new characters, handy exports for other scripts, and a large ready-made catalogue (47,000+ item variants, 27,000+ sold in shops).

## Screenshots

<img src="docs/shop-en.png" alt="Shop" width="100%">

<img src="docs/showcase.png" alt="Shop, cart and wardrobe" width="100%">

| Cart & try-on | Wardrobe |
| :---: | :---: |
| <img src="docs/cart-en.png" alt="Cart"> | <img src="docs/wardrobe-en.png" alt="Wardrobe"> |

| Persian (right-to-left) |
| :---: |
| <img src="docs/shop-fa.png" alt="Persian UI"> |

---

## Requirements

- A FiveM server with **one** of: `es_extended`, `qb-core`, or an *essentialmode*-based ESX
- [`oxmysql`](https://github.com/overextended/oxmysql)
- Optional: `skinchanger` (ESX). Without it the resource applies clothing directly to the ped.

## Installation

1. Drop the folder into your `resources` directory (any folder name works).
2. Make sure `oxmysql` and your framework start **before** this resource:

   ```cfg
   ensure oxmysql
   ensure es_extended   # or qb-core
   ensure Unique_Clothe
   ```

3. Start the server. The required database tables are created automatically.
4. Walk into any shop marker, or type `/wardrobe`.

Out of the box the console prints the detected setup:

```
[Unique_Clothe] framework: qb | storage: database | locale: en
```

## Frameworks and storage

| Setting | Values | Notes |
| --- | --- | --- |
| `Config.Framework` | `'auto'`, `'esx'`, `'qb'`, `'essentialmode'` | `auto` checks for `qb-core`, then `es_extended`, then `essentialmode`. |
| `Config.Storage` | `'auto'`, `'inventory'`, `'database'` | `auto` = `inventory` on essentialmode servers, `database` everywhere else. |
| `Config.SkinMode` | `'auto'`, `'skinchanger'`, `'native'` | `auto` uses `skinchanger` when it is running, otherwise native ped components. |

**Inventory storage** registers one item per clothing piece at runtime (`tshirt_m_12_3`, …) and supports outfit packs.
It works with the ESX default inventory, `qb-inventory` and essentialmode inventories. It does **not** work with `ox_inventory`, whose items must be declared in advance. Use `database` storage there.

**Database storage** keeps ownership in the `unique_clothe_owned` table. Nothing needs to be registered in your inventory, and the wardrobe menu is how players wear and remove pieces.

> **Status:** the ESX/essentialmode path comes from a real server setup. The modern-ESX and QBCore adapters are covered by offline mock tests but have had less live mileage — please open an issue if something misbehaves on your stack.

## Configuration

Everything lives in [`config.lua`](config.lua).

| Option | Default | Description |
| --- | --- | --- |
| `Locale` | `'en'` | Language file to use (see [Languages](#languages)). |
| `Framework` | `'auto'` | See above. |
| `Storage` | `'auto'` | See above. |
| `SkinMode` | `'auto'` | See above. |
| `Key` | `38` | Control used to open a shop (E). |
| `WardrobeCommand` | `'wardrobe'` | Command that opens the wardrobe. `nil` disables it. |
| `WardrobeKey` | `nil` | Optional default key binding for the wardrobe, e.g. `'F5'`. |
| `PriceMultiplier` | `1.0` | Scales every price in `data/clothes.lua`. |
| `CashAccount` | `nil` | Cash account name. `nil` = `money` on ESX, `cash` on QB. |
| `BankAccount` | `'bank'` | Bank account name. |
| `UseBankFallback` | `true` | Take the remainder from the bank when cash is not enough. |
| `OpenCooldown` | `3500` | Milliseconds before a shop can be re-opened. |
| `TryoutEmote` | `nil` | Emote command played on *Try on*, e.g. `'adjusttie'`. |
| `WearAfterBuy` | `true` | Wear purchased clothes immediately. |
| `ClotheWeight` / `PackWeight` | `0.2` / `0.5` | Inventory weights (inventory storage). |
| `MaxPackNameLen` | `30` | Maximum outfit pack name length. |
| `ImageServer` | this resource's `ui/items` | Base URL for item pictures (see below). |
| `StarterClothes` | basic set | Items given to a new character, per gender (`[0]` male, `[1]` female). |
| `Marker` / `Blip` | — | Marker and map blip appearance. |
| `Defaults` | — | Values used when a category is taken off, per gender. |
| `Shops` | 15 shops | Locations, shop categories and marker points. |

### Shops

```lua
{
    blip = vector3(72.254, -1399.102, 28.376),
    categories = { 'tshirt', 'torso', 'pants', 'shoes' },
    points = {
        vector3(72.254, -1399.102, 28.376),
        vector3(75.36, -1391.29, 28.38),
    },
}
```

Set `mask = true` on a shop to use the mask blip. Only the listed `categories` are sold there, and the server enforces it.

### Item pictures

Pictures are looked up at:

```
<ImageServer>/clothes/<category>/<item_name>.png
```

Put your own transparent PNGs (square, about 256×256) in `ui/items/clothes/<category>/`, for example `ui/items/clothes/tshirt/tshirt_m_12_3.png`. Outfit packs use `clothes/menu/box.png`. Pieces without a picture get a clean built-in placeholder, so nothing breaks while you fill the folder. To host pictures elsewhere, set `Config.ImageServer = 'https://images.example.com'`.

### Catalogue

`data/clothes.lua` lists every wearable piece:

```lua
{ sex = 0, price = 1500, num = { 12, { 0, 7 } } }
```

`num = { drawable, { firstTexture, lastTexture } }` expands to one item per texture, named `<type>_<m|f>_<drawable>_<texture>` (for example `tshirt_m_12_3`). Entries with `price = 0`, `personal`, `access` or `prime` are never sold in shops but can still be handed out with the exports below.

## Languages

Each language is one file in [`locales/`](locales). English (`en`) and Persian (`fa`) are included.

To add a language:

1. Copy `locales/en.lua` to `locales/de.lua` and change `Locales['en']` to `Locales['de']`.
2. Translate the values. Set `dir = 'rtl'` for right-to-left languages and `digits = 'arab'` to show Eastern Arabic digits.
3. Set `Config.Locale = 'de'` and restart the resource.

Keys that are missing in your file fall back to English. A language file contains:

| Section | Used for |
| --- | --- |
| `types` | Category names (T-Shirt, Pants, …) and item labels |
| `blip` | Map blip names |
| `strings` | Notifications and help text |
| `ui` | Everything inside the interface |

## Developer API

**Server exports**

```lua
exports['Unique_Clothe']:giveClothe(source, 'tshirt_m_12_3')   -- true / false
exports['Unique_Clothe']:hasClothe(source, 'tshirt_m_12_3')    -- true / false
```

**Client exports**

```lua
exports['Unique_Clothe']:openWardrobe()
exports['Unique_Clothe']:toggleClothe(itemName, silent, force)
exports['Unique_Clothe']:unUseByType('tshirt')
exports['Unique_Clothe']:getUsed()                      -- { [itemName] = true }
exports['Unique_Clothe']:getUsedType()                  -- { [category] = true }
exports['Unique_Clothe']:getOwnedClotheByType('pants', true)
exports['Unique_Clothe']:getOwnedPack()
exports['Unique_Clothe']:getClotheData(itemName)
exports['Unique_Clothe']:getImageUrl(itemName)
```

**Events**

```lua
TriggerServerEvent('Unique_Clothe:giveStarter')   -- after character creation: hands over Config.StarterClothes (once per character)
```

**Database tables** (created automatically): `unique_clothe_used`, `unique_clothe_owned`, `unique_clothe_starter`, `unique_clothe_packs`.

## Notes and troubleshooting

- **No supported framework found** — start the framework before this resource, or force it with `Config.Framework`.
- **The shop does not open** — check `Config.Key`, that you are on foot, and that the resource started after `oxmysql`.
- **Clothes reset after relog on QBCore** — persistence of the base appearance belongs to your appearance script. This resource stores what is worn and re-applies it after spawn.
- **Wrong language on item names** — item labels are built when the resource starts; restart it after changing `Config.Locale`.
- **Pictures are placeholders** — add PNGs as described in [Item pictures](#item-pictures).

## Contributing

Issues and pull requests are welcome. Keep changes small and focused, test them on a running server, and make sure new interface text goes through the locale files.

## License

Unique Clothe is free software released under the **GNU Affero General Public License v3.0** — see [`LICENSE`](LICENSE).
You may use, study, modify and share it. If you distribute a modified version, or let others interact with it over a network (for example on a public game server), you must make the corresponding source code of your version available under the same license.

Copyright (C) 2026 Arshia.

Bundled fonts — [Vazirmatn](https://github.com/rastikerdar/vazirmatn) and [Lalezar](https://github.com/BornaIz/Lalezar) — are licensed under the SIL Open Font License 1.1 (see `ui/fonts/`).

---

<div align="center">

Made with care by **Arshia**

</div>
