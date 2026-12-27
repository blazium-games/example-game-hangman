# Hangman with a local lobby

Open project.godot in Blazium and run the main scene. The menu opens offline. Choosing a name or another lobby action connects to a local server on this computer. If the server is unavailable, start it and try again.

## Two-player demo

1. Install Python 3.11 or newer. In a virtual environment in a separate folder, run the following commands from this project.

   ~~~sh
   python -m pip install websockets==15.0.1
   python tests/lobby_fixture.py
   ~~~

   Wait for HANGMAN_FIXTURE_READY. This test server simulates one room on the loopback interface. Stop it with Ctrl+C. It is intended for local testing only.

2. Run two game instances on that machine. Choose different names, create a lobby in one and join it in the other.
3. Mark both players ready. The host starts the round and chooses a word. The other player guesses letters.

This example uses WebSocketPeer with the original Hangman lobby messages, including the all-zero demo game ID. No engine module, addon, account or hosted service is required. The only endpoint is ws://127.0.0.1:8080/connect. If disconnected, set a name again and rejoin the lobby. It does not reuse credentials from older installations.

## Smoke test

With the same local server running and the project imported, run the editor from this folder.

~~~sh
blazium --headless --script res://tests/lobby_smoke.gd
~~~

The tests directory is excluded from imports and exports via .gdignore. Run the script with the editor. The test starts two clients, creates and joins a lobby, verifies readiness, checks the private word stays with the host, passes a guess and leaves. Success prints HANGMAN_LOBBY_OK.
