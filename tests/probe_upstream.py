#!/usr/bin/env python3
"""Probe an OpenAI-compatible upstream without printing credentials."""

import argparse
import json
import os
import sys
import time
import urllib.error
import urllib.request


def redact(value: object) -> object:
    if isinstance(value, str):
        return value[:240]
    return value


class Probe:
    def __init__(self, base: str, key: str, model: str, timeout: int, no_proxy: bool):
        self.base = base.rstrip("/")
        self.key = key
        self.model = model
        self.timeout = timeout
        handlers = [urllib.request.ProxyHandler({})] if no_proxy else []
        self.opener = urllib.request.build_opener(*handlers)

    def request(self, payload: dict, stream: bool = False, auth_key: str | None = None) -> dict:
        req = urllib.request.Request(
            self.base + "/chat/completions",
            data=json.dumps(payload).encode(),
            method="POST",
            headers={
                "Content-Type": "application/json",
                "Authorization": "Bearer " + (self.key if auth_key is None else auth_key),
                "Accept": "text/event-stream" if stream else "application/json",
            },
        )
        try:
            with self.opener.open(req, timeout=self.timeout) as resp:
                raw = resp.read().decode("utf-8", "replace")
                if stream:
                    return {"ok": True, "status": resp.status, "raw": raw}
                return {"ok": True, "status": resp.status, "json": json.loads(raw)}
        except urllib.error.HTTPError as exc:
            return {"ok": False, "status": exc.code, "error": redact(exc.read().decode("utf-8", "replace"))}
        except Exception as exc:  # network errors are the object under test
            return {"ok": False, "status": None, "error": type(exc).__name__ + ": " + str(exc)}

    def models(self) -> dict:
        req = urllib.request.Request(
            self.base + "/models",
            headers={"Authorization": "Bearer " + self.key, "Accept": "application/json"},
        )
        try:
            with self.opener.open(req, timeout=self.timeout) as resp:
                return {"ok": True, "status": resp.status, "json": json.loads(resp.read().decode())}
        except urllib.error.HTTPError as exc:
            return {"ok": False, "status": exc.code, "error": redact(exc.read().decode("utf-8", "replace"))}
        except Exception as exc:
            return {"ok": False, "status": None, "error": type(exc).__name__ + ": " + str(exc)}

    def basic(self) -> dict:
        resp = self.request({
            "model": self.model,
            "messages": [
                {"role": "system", "content": "You are concise."},
                {"role": "user", "content": "Reply with exactly: PONG"},
            ],
            "max_tokens": 80,
            "temperature": 0,
        })
        if not resp.get("ok"):
            return resp
        choice = resp["json"].get("choices", [{}])[0]
        message = choice.get("message", {})
        content = message.get("content") or ""
        return {
            "ok": "PONG" in content,
            "status": resp["status"],
            "content": content,
            "finish_reason": choice.get("finish_reason"),
            "usage": resp["json"].get("usage"),
        }

    def streaming(self) -> dict:
        resp = self.request({
            "model": self.model,
            "messages": [{"role": "user", "content": "Count from 1 to 3, separated by spaces."}],
            "max_tokens": 160,
            "temperature": 0,
            "stream": True,
        }, stream=True)
        if not resp.get("ok"):
            return resp
        events = 0
        malformed = 0
        text = ""
        finish = None
        for line in resp["raw"].splitlines():
            if not line.startswith("data:"):
                continue
            data = line[5:].strip()
            if data == "[DONE]":
                continue
            try:
                obj = json.loads(data)
                events += 1
                choice = (obj.get("choices") or [{}])[0]
                delta = choice.get("delta") or {}
                text += delta.get("content") or ""
                finish = choice.get("finish_reason") or finish
            except Exception:
                malformed += 1
        return {
            "ok": bool(events) and not malformed and "1" in text and "3" in text,
            "status": resp["status"],
            "events": events,
            "content": text,
            "finish_reason": finish,
            "malformed_events": malformed,
        }

    def tools(self) -> dict:
        tool = {
            "type": "function",
            "function": {
                "name": "get_current_weather",
                "description": "Get current weather for a city",
                "parameters": {
                    "type": "object",
                    "properties": {"city": {"type": "string", "description": "City name"}},
                    "required": ["city"],
                    "additionalProperties": False,
                },
            },
        }
        messages = [{"role": "user", "content": "Use the get_current_weather tool for Shanghai. Do not answer from your own knowledge."}]
        first = self.request({
            "model": self.model,
            "messages": messages,
            "tools": [tool],
            "tool_choice": "auto",
            "max_tokens": 300,
            "temperature": 0,
        })
        if not first.get("ok"):
            return {"ok": False, "first": first}
        choice = first["json"].get("choices", [{}])[0]
        message = choice.get("message", {})
        calls = message.get("tool_calls") or []
        out = {
            "ok": False,
            "first_status": first["status"],
            "finish_reason": choice.get("finish_reason"),
            "tool_call_count": len(calls),
        }
        if not calls:
            out["content"] = message.get("content")
            return out
        call = calls[0]
        out["first_tool"] = {
            "id": call.get("id"),
            "name": (call.get("function") or {}).get("name"),
            "arguments": (call.get("function") or {}).get("arguments"),
        }
        second_messages = messages + [
            message,
            {
                "role": "tool",
                "tool_call_id": call.get("id"),
                "content": json.dumps({"city": "Shanghai", "temperature": "22C", "condition": "clear"}),
            },
        ]
        second = self.request({
            "model": self.model,
            "messages": second_messages,
            "tools": [tool],
            "tool_choice": "auto",
            "max_tokens": 300,
            "temperature": 0,
        })
        if not second.get("ok"):
            out["second"] = second
            return out
        second_choice = second["json"].get("choices", [{}])[0]
        second_content = (second_choice.get("message") or {}).get("content") or ""
        out["second_status"] = second["status"]
        out["second_content"] = second_content
        out["second_finish_reason"] = second_choice.get("finish_reason")
        out["ok"] = bool(second_content)
        return out

    def streaming_tools(self) -> dict:
        tool = {
            "type": "function",
            "function": {
                "name": "read_file",
                "description": "Read a text file",
                "parameters": {
                    "type": "object",
                    "properties": {"path": {"type": "string"}},
                    "required": ["path"],
                    "additionalProperties": False,
                },
            },
        }
        resp = self.request({
            "model": self.model,
            "messages": [{"role": "user", "content": "Use the read_file tool to read /tmp/a.txt. Do not answer directly."}],
            "tools": [tool],
            "tool_choice": "auto",
            "max_tokens": 300,
            "temperature": 0,
            "stream": True,
        }, stream=True)
        if not resp.get("ok"):
            return resp
        events = 0
        malformed = 0
        finish = None
        parts = {}
        for line in resp["raw"].splitlines():
            if not line.startswith("data:"):
                continue
            data = line[5:].strip()
            if data == "[DONE]":
                continue
            try:
                obj = json.loads(data)
                events += 1
                choice = (obj.get("choices") or [{}])[0]
                delta = choice.get("delta") or {}
                finish = choice.get("finish_reason") or finish
                for tc in delta.get("tool_calls") or []:
                    idx = tc.get("index", 0)
                    part = parts.setdefault(idx, {"id": "", "name": "", "arguments": ""})
                    part["id"] += tc.get("id") or ""
                    fn = tc.get("function") or {}
                    part["name"] += fn.get("name") or ""
                    part["arguments"] += fn.get("arguments") or ""
            except Exception:
                malformed += 1
        return {
            "ok": bool(events) and not malformed and finish == "tool_calls" and bool(parts),
            "status": resp["status"],
            "events": events,
            "finish_reason": finish,
            "tool_parts": parts,
            "malformed_events": malformed,
        }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--mode", choices=["basic", "streaming", "tools", "streaming-tools", "models", "all"], default="all")
    parser.add_argument("--output")
    parser.add_argument("--timeout", type=int, default=90)
    parser.add_argument("--no-proxy", action="store_true", help="Bypass proxy environment variables")
    args = parser.parse_args()

    base = os.environ.get("UPSTREAM_API_BASE", "").rstrip("/")
    key = os.environ.get("UPSTREAM_API_KEY", "")
    model = os.environ.get("UPSTREAM_MODEL", "")
    missing = [name for name, value in [("UPSTREAM_API_BASE", base), ("UPSTREAM_API_KEY", key), ("UPSTREAM_MODEL", model)] if not value]
    if missing:
        print("missing required environment: " + ", ".join(missing), file=sys.stderr)
        return 2

    probe = Probe(base, key, model, args.timeout, args.no_proxy)
    modes = ["models", "basic", "streaming", "tools", "streaming_tools"] if args.mode == "all" else [args.mode.replace("-", "_")]
    result = {
        "started_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "api_base": base,
        "model": model,
        "checks": {},
    }
    ok = True
    for mode in modes:
        check = getattr(probe, mode)()
        result["checks"][mode] = check
        ok = ok and bool(check.get("ok"))

    if args.mode == "models":
        models = result["checks"].get("models", {})
        if models.get("ok"):
            ids = [item.get("id") for item in models.get("json", {}).get("data", [])]
            result["model_ids"] = ids
            result["checks"]["models"]["ok"] = model in ids
            ok = bool(result["checks"]["models"]["ok"])

    if args.output:
        with open(args.output, "w", encoding="utf-8") as fh:
            json.dump(result, fh, indent=2, ensure_ascii=False)
            fh.write("\n")
    print(json.dumps(result, indent=2, ensure_ascii=False))
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
