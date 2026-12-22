#!/usr/bin/env bash
# Sourced by desktop.sh in the isolated three-monitor session.
matches 0 tray bars
matches ok tray add
until_true matches 3 tray bars
open tray
until_true matches Launch,Menu tray items
matches ok tray Menu
until_true matches open tray menu
matches ok tray drop
until_true matches Launch tray items
matches closed tray menu
matches ok tray Launch
matches 1 tray activations
until_true matches "${triple:?}" list
open tray
until_true matches Launch tray items
matches ok tray clear
until_true matches 0 tray bars
until_true matches "$triple" list
