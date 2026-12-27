"""Single local Hangman room for the example. Run with websockets 15.0.1."""
import argparse
import asyncio
import json
from itertools import count

from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed


connections = {}
room = {}
members = {}
secret = {}
next_peer = count(1)
lock = asyncio.Lock()


async def send(peer, command, data=None, request_id="", message=""):
    packet = dict(data or {})
    if request_id:
        packet["id"] = request_id
    try:
        await connections[peer].send(json.dumps(
            {"command": command, "data": packet, "message": message}
        ))
    except ConnectionClosed:
        pass


async def broadcast(command, data, sender, request_id):
    for target in members:
        await send(target, command, data, request_id if target == sender else "")


async def leave(peer, request_id="", kicked=False):
    if peer not in members:
        return
    if peer == room["host"]:
        await broadcast("lobby_left", {}, peer, request_id)
        for player in members.values():
            player["ready"] = False
        room.clear()
        secret.clear()
        members.clear()
    else:
        members.pop(peer)["ready"] = False
        room["players"] = len(members)
        await send(peer, "lobby_kicked" if kicked else "lobby_left", {}, request_id)
        await broadcast("peer_left", {"peer_id": peer, "kicked": kicked}, peer, "")


async def handle(player, command, data):
    peer = player["id"]
    request_id = data["id"]
    if command == "user_data":
        player["user_data"] = data["user_data"]
        await send(peer, "peer_user_data", {"peer_id": peer, "user_data": player["user_data"]}, request_id)
    elif command == "list_lobby":
        shown = [room] if room and not room["sealed"] else []
        await send(peer, "lobby_list", {"lobbies": shown}, request_id)
    elif command in ("create_lobby", "join_lobby"):
        creating = command == "create_lobby"
        if creating:
            if room:
                raise ValueError("This demo hosts one room at a time.")
            secret["password"] = data["password"]
            room.update(id="local", name=data["name"], host=peer, sealed=data["sealed"],
                        max_players=data["max_players"], tags=data["tags"], public_data={},
                        has_password=bool(data["password"]))
        else:
            if not room or room["id"] != data["lobby_id"] or room["sealed"]:
                raise ValueError("Room unavailable.")
            if data["password"] != secret["password"]:
                raise ValueError("Incorrect password.")
            if peer in members or len(members) >= room["max_players"]:
                raise ValueError("Cannot join this room.")
            await broadcast("peer_joined", {"peer": player}, peer, "")
        members[peer] = player
        room["players"] = len(members)
        await send(peer, "lobby_created" if creating else "joined_lobby",
                   {"lobby": room, "peers": list(members.values())}, request_id)
    elif peer not in members:
        raise ValueError("Join a room first.")
    elif command == "leave_lobby":
        await leave(peer, request_id)
    elif command in ("lobby_ready", "lobby_unready"):
        player["ready"] = command == "lobby_ready"
        await broadcast("peer_ready" if player["ready"] else "peer_unready",
                        {"peer_id": peer}, peer, request_id)
    elif command == "chat_lobby":
        await broadcast("peer_chat", {"from_peer": peer, "chat_data": data["chat"]}, peer, request_id)
    elif command == "lobby_notify":
        await send(room["host"], "peer_notify", {"from_peer": peer, "peer_data": data["peer_data"]})
        await send(peer, "lobby_notify_sent", {}, request_id)
    elif peer != room["host"]:
        raise ValueError("Only the host can do that.")
    elif command == "lobby_data":
        private = data["is_private"]
        state = secret.setdefault("answer", {}) if private else room["public_data"]
        for key, value in data["lobby_data"].items():
            if value is None:
                state.pop(key, None)
            else:
                state[key] = value
        update = {"lobby_data": state, "is_private": private}
        if private:
            await send(peer, command, update, request_id)
        else:
            await broadcast(command, update, peer, request_id)
    elif command == "lobby_tags":
        room["tags"].update(data["tags"])
        await broadcast(command, {"tags": room["tags"]}, peer, request_id)
    elif command in ("seal_lobby", "unseal_lobby"):
        room["sealed"] = command == "seal_lobby"
        await broadcast("lobby_sealed" if room["sealed"] else "lobby_unsealed", {}, peer, request_id)
    elif command == "kick_peer":
        if data["peer_id"] not in members or data["peer_id"] == peer:
            raise ValueError("Choose a guest to remove.")
        await leave(data["peer_id"], kicked=True)
        await send(peer, "kick_peer", {}, request_id)
    else:
        raise ValueError("Unknown demo command.")


async def connected(socket):
    if socket.request.path != "/connect":
        await socket.close(1008)
        return
    peer = str(next(next_peer))
    player = {"id": peer, "ready": False, "user_data": {}}
    connections[peer] = socket
    try:
        await send(peer, "peer_state", {"peer": player})
        async for message in socket:
            packet = json.loads(message)
            data = packet["data"]
            async with lock:
                try:
                    await handle(player, packet["command"], data)
                except ValueError as error:
                    await send(peer, "error", {}, data["id"], str(error))
    except ConnectionClosed:
        pass
    finally:
        async with lock:
            await leave(peer)
            del connections[peer]


def allowed_origins(web_port=None):
    origins = [None]  # Native WebSocketPeer sends no Origin header.
    if web_port is not None:
        if not 1 <= web_port <= 65535:
            raise ValueError("Use an HTTP port between 1 and 65535.")
        origin = "http://127.0.0.1"
        origins.append(origin if web_port == 80 else f"{origin}:{web_port}")
    return origins


async def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--web-port", type=int, help="Also allow the local HTTP game page on 127.0.0.1 at this port")
    args = parser.parse_args()
    try:
        origins = allowed_origins(args.web_port)
    except ValueError as error:
        parser.error(str(error))
    async with serve(connected, "127.0.0.1", 8080, subprotocols=["blazium"],
                     origins=origins, max_size=16384) as server:
        print("HANGMAN_FIXTURE_READY", flush=True)
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main())
