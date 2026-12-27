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

## Local browser export

A browser sends the origin of the page that opened the connection. The fixture accepts native clients only by default. For a local browser test, serve the exported Web folder over HTTP on the same computer. For example, in that folder run `python -m http.server 8911 --bind 127.0.0.1`. Start the fixture from the project folder with `python tests/lobby_fixture.py --web-port 8911` and open `http://127.0.0.1:8911/`. Use the same port in all three places. The lobby itself still listens on port 8080.

The flag allows that one page origin alongside native clients. Stop the server when you finish testing. A public page, a file opened directly from disk or a different host such as `localhost` will not match.

If the connection drops during a chat message, the sender may time out even if the room receives it later. Enter your name again, rejoin an open room and check with the other players before resending. If the host left or the server restarted, create a new room.

## Earlier SDK projects

If you already run the native LobbyClient on an older SDK, keep your existing project or use the [original SDK example](https://github.com/blazium-games/example-game-hangman/tree/53383ef1847cbe88c9fd44c1fce0865dffd4ac51). That version uses the SDK server settings and reconnect tokens. It requires the native lobby classes.

The new example demonstrates local play on editors without those classes. It does not connect to the previous hosted lobby, handle Discord routing or automatically rejoin a session. It is not a replacement for an existing hosted deployment.

## Smoke test

With the same local server running and the project imported, run the editor from this folder.

~~~sh
blazium --headless --script res://tests/lobby_smoke.gd
~~~

The tests directory is excluded from imports and exports via .gdignore. Run the script with the editor. The test starts two clients, creates and joins a lobby, verifies readiness, checks the private word stays with the host, passes a guess and leaves. Success prints HANGMAN_LOBBY_OK.
