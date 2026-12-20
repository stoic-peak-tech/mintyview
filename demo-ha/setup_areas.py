#!/usr/bin/env python3
"""Creates rooms in the DEMO Home Assistant and puts the fake devices in them.

    pip3 install websockets
    HA_URL=http://localhost:8124 HA_TOKEN=<long-lived token from the demo> python3 setup_areas.py

Add --list to print every entity ID instead (to check the names in ROOMS below).
The token is read from the environment and is never saved anywhere.
"""
import json
import os
import sys

from websockets.sync.client import connect

URL = os.environ.get("HA_URL", "http://localhost:8124").rstrip("/")
TOKEN = os.environ.get("HA_TOKEN")
if not TOKEN:
    sys.exit("Set HA_TOKEN to a long-lived access token from the demo Home Assistant.")

ROOMS = {
    "Living Room": [
        "light.living_room_rgbww_lights", "fan.living_room_fan", "cover.living_room_window",
        "media_player.living_room", "climate.hvac",
    ],
    "Kitchen": [
        "light.kitchen_lights", "cover.kitchen_window", "lock.kitchen_door", "media_player.lounge_room",
    ],
    "Bedroom": [
        "light.bed_light", "fan.ceiling_fan", "media_player.bedroom", "climate.heatpump",
    ],
    "Office": [
        "light.office_rgbw_lights", "climate.ecobee", "switch.ac",
    ],
    "Front Porch": [
        "light.entrance_color_white_lights", "lock.front_door", "camera.demo_camera",
    ],
    "Garage": [
        "cover.garage_door", "cover.hall_window", "switch.decorative_lights",
    ],
}

ws_url = URL.replace("http", "ws", 1) + "/api/websocket"
counter = 0


def call(ws, payload):
    global counter
    counter += 1
    ws.send(json.dumps({"id": counter, **payload}))
    while True:
        reply = json.loads(ws.recv())
        if reply.get("id") == counter:
            return reply


with connect(ws_url) as ws:
    json.loads(ws.recv())  # auth_required
    ws.send(json.dumps({"type": "auth", "access_token": TOKEN}))
    if json.loads(ws.recv()).get("type") != "auth_ok":
        sys.exit("Home Assistant refused the token.")

    if "--list" in sys.argv:
        for e in sorted(call(ws, {"type": "config/entity_registry/list"})["result"], key=lambda e: e["entity_id"]):
            print(e["entity_id"])
        sys.exit(0)

    existing = {a["name"]: a["area_id"] for a in call(ws, {"type": "config/area_registry/list"})["result"]}
    registry = {e["entity_id"]: e for e in call(ws, {"type": "config/entity_registry/list"})["result"]}
    states = {s["entity_id"] for s in call(ws, {"type": "get_states"})["result"]}
    placed, unregistered, problems = 0, [], []
    for room, entity_ids in ROOMS.items():
        area_id = existing.get(room)
        if not area_id:
            area_id = call(ws, {"type": "config/area_registry/create", "name": room})["result"]["area_id"]
            existing[room] = area_id
            print(f"Created room: {room}")
        for entity_id in entity_ids:
            entry = registry.get(entity_id)
            if entry is None:
                # Exists only as a state (no unique ID), so Home Assistant can't give it a room.
                (unregistered if entity_id in states else problems).append(entity_id)
                continue
            r = call(ws, {"type": "config/entity_registry/update", "entity_id": entity_id, "area_id": area_id})
            if not r.get("success") and entry.get("device_id"):
                # Entities named after their device take the room from the device.
                r = call(ws, {"type": "config/device_registry/update", "device_id": entry["device_id"], "area_id": area_id})
            if r.get("success"):
                placed += 1
            else:
                problems.append(f"{entity_id}: {(r.get('error') or {}).get('message', 'unknown error')}")

print(f"Placed {placed} devices in rooms.")
if unregistered:
    print("Left without a room (they still work in the app; locks and cameras show up on their own tabs):")
    for e in unregistered:
        print("  ", e)
if problems:
    print("Could not place:")
    for e in problems:
        print("  ", e)
