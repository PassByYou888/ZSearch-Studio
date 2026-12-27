#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""ZSearch Studio native MCP server (stdio, newline-delimited JSON-RPC 2.0).

Exposes ZSearch Studio search + Z-series crawler suite as MCP tools so that
Z-AgentHub / Z-AgentChat agent loops can call them directly:

    python core/zsearch_mcp.py --stdio [--zsearch <zsearch.exe>] [--root <crawler_root>]

Tools:
    zsearch_search  - run ZSearch Studio CLI search (multi-engine + optional crawler escalation)
    zsearch_crawl   - run the Z-series six-crawler bridge directly for a query / seed URLs
    zsearch_crawlers- list availability of zCrawl/zScrapling/zTrafilatura/zYtDlp/zColly/zKatana
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(HERE)
BRIDGE = os.path.join(HERE, "zcrawler_bridge.py")
PROTOCOL_VERSION = "2024-11-05"
SERVER_NAME = "zsearch-mcp"
SERVER_VERSION = "1.5.0"

_CRAWLERS = ["zcrawl", "zscrapling", "ztrafilatura", "zytdlp", "zcolly", "zkatana"]


def _find_exe(explicit: str = "") -> str:
    for cand in (
        explicit,
        os.environ.get("ZSEARCH_EXE", ""),
        os.path.join(REPO, "bin", "zsearch.exe"),
        os.path.join(REPO, "dist", "stage", "app", "zsearch.exe"),
    ):
        if cand and os.path.isfile(cand):
            return cand
    return ""


def _run_json(cmd, timeout_s: float = 90.0):
    proc = subprocess.run(
        cmd, cwd=REPO, capture_output=True, text=True, encoding="utf-8", errors="replace",
        timeout=timeout_s,
    )
    out = (proc.stdout or "").strip()
    try:
        return json.loads(out), proc.returncode, (proc.stderr or "").strip()
    except Exception:
        return None, proc.returncode, ((proc.stderr or "") + "\n" + out).strip()[:4000]


def _load_out(path: str):
    try:
        with open(path, "r", encoding="utf-8-sig") as f:
            return json.load(f)
    except Exception:
        return None


class Server:
    def __init__(self, zsearch_exe: str = "", crawler_root: str = ""):
        self.zsearch_exe = _find_exe(zsearch_exe)
        self.crawler_root = crawler_root or os.environ.get("ZCRAWLER_ROOT", "")

    # ------------------------------------------------------------- tools
    def tools(self):
        return [
            {
                "name": "zsearch_search",
                "description": "使用 ZSearch Studio 做多引擎深度搜索；crawler=true 时会按结果自动调度 Z 系爬虫做一级/二级增强抓取（可选指定 crawlers 列表）。返回结构化搜索结果。",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "query": {"type": "string", "description": "搜索问题或关键词"},
                        "engines": {"type": "string", "description": "可选，逗号分隔的引擎 id（bing,ddg,baidu 等），缺省用全部已启用引擎"},
                        "crawler": {"type": "boolean", "description": "是否启用 Z 系爬虫增强抓取，默认 false"},
                        "crawlers": {"type": "array", "items": {"type": "string"}, "description": "可选，指定启用的爬虫子集：zcrawl/zscrapling/ztrafilatura/zytdlp/zcolly/zkatana"},
                        "max_results": {"type": "integer", "description": "返回条目上限，默认 10"},
                    },
                    "required": ["query"],
                },
            },
            {
                "name": "zsearch_crawl",
                "description": "直接调用 ZSearch Studio 的 Z 系爬虫桥（六个爬虫自动分工）：给定搜索意图/种子 URL，抓取一级、二级网页并汇总文本、图片、下载链接等信息。",
                "inputSchema": {
                    "type": "object",
                    "properties": {
                        "query": {"type": "string", "description": "爬取目标描述（如：找某电影的下载链接、找某主题图片）"},
                        "seeds": {"type": "array", "items": {"type": "string"}, "description": "可选，起始 URL 列表"},
                        "site": {"type": "string", "description": "可选，限定站点域名"},
                        "result_types": {"type": "array", "items": {"type": "string"}, "description": "可选，期望结果类型：web/image/video/download/doc"},
                        "crawlers": {"type": "array", "items": {"type": "string"}, "description": "可选，指定爬虫子集"},
                        "depth": {"type": "integer", "description": "抓取深度 1 或 2，默认 2"},
                        "max_pages": {"type": "integer", "description": "最多抓取页面数 2-30，默认 6"},
                        "timeout_s": {"type": "number", "description": "单次超时秒数，默认 20"},
                    },
                },
            },
            {
                "name": "zsearch_crawlers",
                "description": "探测 Z 系六个爬虫（zCrawl/zScrapling/zTrafilatura/zYtDlp/zColly/zKatana）在本机的可用状态。",
                "inputSchema": {"type": "object", "properties": {}},
            },
        ]

    def call(self, name: str, args: dict):
        args = args if isinstance(args, dict) else {}
        if name == "zsearch_crawlers":
            proc = subprocess.run(
                [sys.executable, "-X", "utf8", BRIDGE, "--probe"]
                + (["--root", self.crawler_root] if self.crawler_root else []),
                cwd=REPO, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=60,
            )
            return proc.stdout.strip() or proc.stderr.strip() or "{}"
        if name == "zsearch_search":
            return self._search(args)
        if name == "zsearch_crawl":
            return self._crawl(args)
        raise ValueError(f"unknown tool: {name}")

    def _search(self, args: dict) -> str:
        query = str(args.get("query") or "").strip()
        if not query:
            return "缺少 query"
        if not self.zsearch_exe:
            return json.dumps({"ok": False, "error": "未找到 zsearch.exe（可用 --zsearch 或 ZSEARCH_EXE 指定）"}, ensure_ascii=False)
        with tempfile.TemporaryDirectory(prefix="zsearch-mcp-") as tmp:
            out = os.path.join(tmp, "out.json")
            cmd = [
                self.zsearch_exe, "--cli", "--query=" + query, "--out=" + out,
                "--provider=off", "--manual", "--max-per-engine=6", "--timeout=12",
                "--no-ai-filter", "--no-feedback",
            ]
            if args.get("engines"):
                cmd.append("--engines=" + str(args.get("engines")))
            if args.get("crawler"):
                cmd.append("--crawler")
            crawlers = [c for c in (args.get("crawlers") or []) if c in _CRAWLERS]
            for c in crawlers:
                cmd.append("--crawler-" + c)
            try:
                proc = subprocess.run(
                    cmd, cwd=REPO, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120,
                )
            except subprocess.TimeoutExpired:
                return json.dumps({"ok": False, "error": "zsearch.exe 搜索超时"}, ensure_ascii=False)
            data = _load_out(out)
            if data is None:
                return ((proc.stderr or "") + "\n" + (proc.stdout or "")).strip()[:4000] or "{}"
            return self._summarize_search(data, args)

    @staticmethod
    def _summarize_search(data: dict, args: dict) -> str:
        limit = max(1, min(50, int(args.get("max_results") or 10)))
        items = data.get("items") or data.get("results") or []
        kept = []
        for it in items[:limit]:
            if not isinstance(it, dict):
                continue
            kept.append({
                k: it.get(k) for k in ("title", "url", "snippet", "engine", "score", "source", "kind")
                if it.get(k) not in (None, "")
            })
        crawl = None
        for key in ("crawl", "crawler", "crawl_result", "crawl_summary"):
            if data.get(key):
                crawl = data.get(key)
                break
        return json.dumps({
            "ok": True, "query": data.get("query") or args.get("query"),
            "total": len(items), "count": len(kept), "items": kept,
            "crawl": crawl,
        }, ensure_ascii=False)[:12000]

    def _crawl(self, args: dict) -> str:
        req = {
            "query": str(args.get("query") or "").strip(),
            "intent": "crawl",
            "seeds": list(args.get("seeds") or []),
            "site": str(args.get("site") or "").strip(),
            "result_types": list(args.get("result_types") or []),
            "crawlers": [c for c in (args.get("crawlers") or []) if c in _CRAWLERS],
            "options": {
                "depth": int(args.get("depth") or 2),
                "max_pages": int(args.get("max_pages") or 6),
                "timeout_s": float(args.get("timeout_s") or 20),
            },
        }
        if not req["query"] and not req["seeds"]:
            return "缺少 query 或 seeds"
        if self.crawler_root:
            req["options"]["crawler_root"] = self.crawler_root
        with tempfile.TemporaryDirectory(prefix="zsearch-crawl-") as tmp:
            req_path = os.path.join(tmp, "req.json")
            out_path = os.path.join(tmp, "out.json")
            with open(req_path, "w", encoding="utf-8") as f:
                json.dump(req, f, ensure_ascii=False)
            timeout = max(30.0, float(req["options"]["timeout_s"]) * 3 + 15)
            try:
                subprocess.run(
                    [sys.executable, "-X", "utf8", BRIDGE, "--request", req_path, "--out", out_path],
                    cwd=REPO, capture_output=True, text=True, encoding="utf-8", errors="replace",
                    timeout=timeout,
                )
            except subprocess.TimeoutExpired:
                return json.dumps({"ok": False, "error": "爬虫桥超时"}, ensure_ascii=False)
            data = _load_out(out_path) or {}
            text = json.dumps(data, ensure_ascii=False, default=str)
            return text[:16000]


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(prog="zsearch_mcp", description="ZSearch Studio MCP stdio server")
    ap.add_argument("--stdio", action="store_true")
    ap.add_argument("--zsearch", default="", help="zsearch.exe path override")
    ap.add_argument("--root", default="", help="crawler suite root override")
    ap.add_argument("--list-tools", action="store_true")
    args = ap.parse_args(argv)
    srv = Server(args.zsearch, args.root)
    if args.list_tools:
        print(json.dumps({"tools": srv.tools()}, ensure_ascii=False, indent=2))
        return 0
    if not args.stdio:
        ap.print_help()
        return 0

    def send(obj):
        sys.stdout.write(json.dumps(obj, ensure_ascii=False) + "\n")
        sys.stdout.flush()

    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except Exception:
            continue
        mid = msg.get("id")
        method = msg.get("method")
        params = msg.get("params") or {}
        if method == "initialize":
            send({"jsonrpc": "2.0", "id": mid, "result": {
                "protocolVersion": PROTOCOL_VERSION,
                "capabilities": {"tools": {}},
                "serverInfo": {"name": SERVER_NAME, "version": SERVER_VERSION},
            }})
        elif method in ("notifications/initialized", "notifications/cancelled"):
            continue
        elif method == "ping":
            send({"jsonrpc": "2.0", "id": mid, "result": {}})
        elif method == "tools/list":
            send({"jsonrpc": "2.0", "id": mid, "result": {"tools": srv.tools()}})
        elif method == "tools/call":
            name = params.get("name") or ""
            targs = params.get("arguments") or {}
            try:
                text = srv.call(name, targs)
                send({"jsonrpc": "2.0", "id": mid, "result": {
                    "content": [{"type": "text", "text": str(text)}], "isError": False,
                }})
            except Exception as exc:  # noqa: BLE001
                send({"jsonrpc": "2.0", "id": mid, "result": {
                    "content": [{"type": "text", "text": f"{type(exc).__name__}: {exc}"}], "isError": True,
                }})
        elif mid is not None:
            send({"jsonrpc": "2.0", "id": mid, "error": {"code": -32601, "message": f"method not found: {method}"}})
    return 0


if __name__ == "__main__":
    raise SystemExit(main())