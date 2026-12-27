# Hangman with a local lobby

Open project.godot in Blazium and run the main scene. The menu opens offline. Choosing a name or another lobby action connects to a local server on this computer. If the server is unavailable, start it and try again.

## Two-player demo

1. Use Go 1.23.2 or newer and the [Blazium lobby server](https://github.com/blazium-games/blazium-lobby/tree/99d5002a682e1742e044906787cb067b4bea1878). Run the following command from its checkout on an isolated development machine. The server binds port 8080 on all interfaces, so block external access.

   ~~~sh
   go run -tags=lobby .
   ~~~

2. Run two game instances on that machine. Choose different names, create a lobby in one and join it in the other.
3. Mark both players ready. The host starts the round and chooses a word. The other player guesses letters.

This example uses WebSocketPeer and the original blazium-lobby protocol, including the all-zero demo game ID. No engine module, addon, account or hosted service is required. The only endpoint is ws://127.0.0.1:8080/connect. If disconnected, set a name again and rejoin the lobby. It does not reuse credentials from older installations.

## Smoke test

With the same local server running and the project imported, run the editor from this folder.

~~~sh
blazium --headless --script res://tests/lobby_smoke.gd
~~~

The test starts two clients, creates and joins a lobby, verifies readiness, checks the private word stays with the host, passes a guess and leaves. Success prints HANGMAN_LOBBY_OK.
