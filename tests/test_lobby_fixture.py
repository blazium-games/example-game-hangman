"""Run python tests/test_lobby_fixture.py with the demo's websockets dependency."""
import json
import unittest

from websockets.asyncio.client import connect
from websockets.asyncio.server import serve
from websockets.exceptions import InvalidStatus

from lobby_fixture import allowed_origins, connected


class OriginTests(unittest.IsolatedAsyncioTestCase):
    async def check_connections(self, port, accepted, rejected):
        async with serve(connected, "127.0.0.1", 0, subprotocols=["blazium"],
                         origins=allowed_origins(port)) as server:
            endpoint = f"ws://127.0.0.1:{server.sockets[0].getsockname()[1]}/connect"
            for origin in accepted:
                async with connect(endpoint, origin=origin, subprotocols=["blazium"], proxy=None) as socket:
                    self.assertEqual(json.loads(await socket.recv())["command"], "peer_state")
            for origin in rejected:
                with self.assertRaises(InvalidStatus) as result:
                    async with connect(endpoint, origin=origin, subprotocols=["blazium"], proxy=None):
                        self.fail(f"Accepted {origin}")
                self.assertEqual(result.exception.response.status_code, 403)

    async def test_native_default(self):
        await self.check_connections(None, [None], ["http://127.0.0.1:8911", "null"])

    async def test_explicit_loopback_origin(self):
        await self.check_connections(8911, [None, "http://127.0.0.1:8911"],
                                     ["http://127.0.0.1:8912", "http://localhost:8911",
                                      "https://example.invalid", "null"])

    def test_http_port(self):
        self.assertEqual(allowed_origins(80), [None, "http://127.0.0.1"])
        for invalid in (0, -1, 65536):
            with self.assertRaises(ValueError):
                allowed_origins(invalid)


if __name__ == "__main__":
    unittest.main()
