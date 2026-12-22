<p align="center"><img src="icon.png" width="160" alt="NoirLootUp"></p>

# NoirLootUp

A dark gothic frame for the loot roll window with live Need, Greed, Pass counters and a class-coloured level-up banner. For WoW Forever (Interface 16001).

Author: Tristan_van_Mecklenburg

## Install / update via WowUp (recommended)

1. Open WowUp and select your WoW Forever installation.
2. Go to **Get Addons -> Install from URL** and paste this repository's URL.
3. Install. WowUp will offer every new release here as a one-click update (you can also enable Auto Update for NoirLootUp in WowUp).

## Manual install

Download the `NoirLootUp-<version>-forever.zip` from the latest release, extract the `NoirLootUp` folder into `World of Warcraft/_forever_/Interface/AddOns/`, and restart the game completely (a `/reload` is not enough for new textures).

## Releasing a new version (maintainer)

Bump `## Version` in `NoirLootUp/NoirLootUp.toc`, commit, and push a tag like `v0.26.0`. The GitHub Action packages the addon and publishes the release automatically.
