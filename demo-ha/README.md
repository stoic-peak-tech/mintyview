# Demo Home Assistant

A throwaway Home Assistant full of fake devices, for taking clean screenshots of Minty View and testing it without touching a real home. Nothing here connects to your real Home Assistant.

## Start it
```
cd demo-ha
docker compose up -d
```
Open http://localhost:8124 and create the owner account (any name and password; this instance is disposable). If macOS asks whether Docker may accept incoming connections, allow it, so the Apple TV can reach it.

## Get a token
In the demo's web page: your profile (bottom left) > Security > Long-lived access tokens > Create token. Copy it. Don't put it in any file in this repo.

## Make rooms
```
pip3 install websockets
HA_URL=http://localhost:8124 HA_TOKEN=<paste token> python3 setup_areas.py
```
This creates Living Room, Kitchen, Bedroom, Office, Front Porch and Garage and files the fake devices in them. It prints any device it couldn't find.

## Point the app at it
Find this Mac's address: `ipconfig getifaddr en0`. In Minty View on the Apple TV: Settings > Sign Out, then set up with `http://<that address>:8124` and the demo token (the phone pairing page works too).

Then:
- Scenes > Choose for Home: pick a few of the six scenes.
- Open a room and tap Favorites on a few devices.
- Cameras > Set up your doorbell: pick `camera.demo_camera` if you want it in the shots.

## When you're done
Settings > Sign Out in the app, then set up again with your real server. Stop the demo with `docker compose down`. To start over from scratch, stop it and delete everything in `demo-ha/config` except `configuration.yaml` and `scenes.yaml`.
