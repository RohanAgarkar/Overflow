#!/usr/bin/env python3
"""UI + OpenAI-compatible proxy: 127.0.0.1:8080 -> backend 127.0.0.1:8081."""
import os
from aiohttp import web, ClientSession, ClientTimeout

BACKEND = os.environ.get("BACKEND", "http://127.0.0.1:8081")
STATIC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "static")
HOP = {"host", "authorization", "content-length", "transfer-encoding", "connection", "accept-encoding"}


async def index(_):
    return web.FileResponse(os.path.join(STATIC, "index.html"))


async def health(_):
    return web.json_response({"status": "ok"})


async def proxy(req: web.Request):
    url = BACKEND + req.path_qs
    headers = {k: v for k, v in req.headers.items() if k.lower() not in HOP}
    body = await req.read()
    sess: ClientSession = req.app["sess"]
    async with sess.request(req.method, url, headers=headers, data=body or None) as r:
        resp = web.StreamResponse(status=r.status)
        for k, v in r.headers.items():
            if k.lower() not in HOP | {"content-encoding"}:
                resp.headers[k] = v
        if "text/event-stream" in r.headers.get("Content-Type", ""):
            resp.headers["Cache-Control"] = "no-cache"
            resp.headers["X-Accel-Buffering"] = "no"
        await resp.prepare(req)
        async for chunk in r.content.iter_any():
            await resp.write(chunk)
        await resp.write_eof()
        return resp


async def on_start(app):
    app["sess"] = ClientSession(timeout=ClientTimeout(total=None, sock_read=None), auto_decompress=False)


async def on_stop(app):
    await app["sess"].close()


app = web.Application(client_max_size=64 * 1024 * 1024)
app.on_startup.append(on_start)
app.on_cleanup.append(on_stop)
app.router.add_get("/", index)
app.router.add_get("/health", health)
app.router.add_route("*", "/v1/{tail:.*}", proxy)

if __name__ == "__main__":
    web.run_app(app, host="127.0.0.1", port=8080, access_log=None)
