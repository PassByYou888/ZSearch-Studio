# -*- coding: utf-8 -*-
"""Z Search crawler bridge: orchestrate the six Z-series crawlers into one plan.

Runs as a one-shot child process started by ZSearch Studio (stdlib only).
The six crawler repositories are imported lazily from their own ``src`` trees;
each of them spawns its own worker process/interpreter, so this bridge never
needs scrapy/trafilatura/yt-dlp installed in its own interpreter.

Usage:
    python zcrawler_bridge.py --probe [--root <crawler_root>]
    python zcrawler_bridge.py --request req.json --out out.json
    python zcrawler_bridge.py --request req.json        (prints JSON to stdout)

Request schema (written by ZSearch.Crawlers.pas):
    {
      "query": "流浪地球 下载",
      "intent": "movie",                    # auto|info|doc|file|movie|video|software|other
      "result_types": ["magnet", "file"],   # optional wanted result shapes
      "site": "example.com",                # optional site focus
      "crawlers": ["zcrawl", "ztrafilatura", ...],   # enabled crawlers
      "options": {"depth": 2, "max_pages": 6, "timeout_s": 20,
                  "download_probe": true, "crawler_root": "",
                  "follow_keywords": []},
      "seeds": [{"title": "...", "url": "https://...", "engine": "bing", "snippet": "..."}]
    }
"""

from __future__ import annotations

import argparse
import concurrent.futures
import importlib
import json
import os
import re
import socket
import sys
import threading
import time
import traceback
import urllib.parse
import urllib.request
from typing import Any, Callable, Dict, List, Optional, Tuple

BRIDGE_VERSION = "1.0.0"

CRAWLERS: Dict[str, Dict[str, str]] = {
    "zcrawl": {"label": "zCrawl", "repo": "zCrawl-LF", "module": "crawllf", "cls": "CrawlEngine"},
    "zscrapling": {"label": "zScrapling", "repo": "zScrapling-LF", "module": "scraplinglf", "cls": "ScraplingEngine"},
    "ztrafilatura": {"label": "zTrafilatura", "repo": "zTrafilatura-LF", "module": "trafilaturalf", "cls": "TrafilaturaEngine"},
    "zytdlp": {"label": "zYtDlp", "repo": "zYtDlp-LF", "module": "ytdlplf", "cls": "YtDlpEngine"},
    "zcolly": {"label": "zColly", "repo": "zColly-LF", "module": "collylf", "cls": "CollyEngine"},
    "zkatana": {"label": "zKatana", "repo": "zKatana-LF", "module": "katana", "cls": "KatanaEngine"},
}
CRAWLER_ORDER = ("zcrawl", "zscrapling", "ztrafilatura", "zytdlp", "zcolly", "zkatana")

VIDEO_HOSTS = (
    "bilibili.com", "b23.tv", "youtube.com", "youtu.be", "v.qq.com", "ixigua.com",
    "douyin.com", "iesdouyin.com", "weibo.com", "twitter.com", "x.com", "soundcloud.com",
    "nicovideo.jp", "twitch.tv", "vimeo.com", "acfun.cn", "iqiyi.com", "youku.com",
)

DOWNLOAD_EXTS = (
    ".torrent", ".mp4", ".mkv", ".avi", ".rmvb", ".mov", ".webm", ".flv", ".ts", ".m4v",
    ".iso", ".zip", ".rar", ".7z", ".exe", ".msi", ".apk", ".dmg", ".mp3", ".flac", ".pdf",
)
IMAGE_EXTS = (".jpg", ".jpeg", ".png", ".webp", ".gif", ".bmp")

MOVIE_KW = (
    "电影", "下载", "磁力", "种子", "torrent", "1080p", "2160p", "4k", "蓝光", "bluray",
    "bdrip", "hdtv", "web-dl", "mp4", "mkv", "迅雷", "百度网盘", "阿里云盘", "夸克",
    "pan.baidu.com", "pan.quark.cn", "aliyundrive", "115.com", "ed2k", "高清",
)
FILE_KW = (
    "下载", "download", "网盘", "附件", "安装包", "软件", "zip", "rar", "7z", "exe", "msi",
    "iso", "apk", "dmg", "setup", "portable", "绿色版", "破解", "百度网盘", "夸克",
)
IMAGE_KW = ("图片", "壁纸", "相册", "photo", "wallpaper", "png", "jpg", "jpeg", "image")

MAGNET_RE = re.compile(r"magnet:\?xt=urn:btih:[A-Za-z0-9]{16,64}[^\s\"'<>\\]*", re.I)
ED2K_RE = re.compile(r"ed2k://\|[^\s\"'<>]+", re.I)
THUNDER_RE = re.compile(r"thunder://[A-Za-z0-9+/=]+", re.I)
URL_RE = re.compile(r"https?://[^\s\"'<>\\\]\)]+", re.I)
HREF_RE = re.compile(r"""<a\b[^>]*?href\s*=\s*["']([^"']+)["'][^>]*>(.*?)</a>""", re.I | re.S)
IMG_RE = re.compile(r"""<img\b[^>]*?(?:data-original|data-src|data-lazy-src|src)\s*=\s*["']([^"']+)["']""", re.I)
TAG_RE = re.compile(r"(?is)<(script|style|noscript)\b.*?</\1>|<[^>]+>")
WS_RE = re.compile(r"[ \t\r\f\v]+")

_ENGINE_CACHE: Dict[str, Tuple[Any, Any, str]] = {}
_ENGINE_ERRORS: Dict[str, str] = {}
_emitted_logs: List[str] = []
_log_lock = threading.Lock()


def log(msg: str) -> None:
    with _log_lock:
        _emitted_logs.append(time.strftime("%H:%M:%S") + " " + msg)


# --------------------------------------------------------------------- discovery
def _script_candidates() -> List[str]:
    here = os.path.dirname(os.path.abspath(__file__))
    out = [
        os.environ.get("ZSEARCH_CRAWLER_ROOT", ""),
        os.environ.get("Z_CRAWLER_ROOT", ""),
        os.path.join(here, "crawlers"),
        os.path.join(os.path.dirname(here), "crawlers"),
        os.path.dirname(here),
        os.getcwd(),
    ]
    for _letter in "RUDS":
        out.append(_letter + ":\\")
    drive = os.path.splitdrive(here)[0]
    if drive:
        out.append(drive + "\\")
    seen = set()
    res = []
    for p in out:
        if p and p not in seen:
            seen.add(p)
            res.append(p)
    return res


def resolve_root(explicit: str = "") -> str:
    cands: List[str] = []
    if explicit:
        cands.append(explicit)
    cands.extend(_script_candidates())
    best, best_n = "", 0
    for c in cands:
        try:
            if not os.path.isdir(c):
                continue
            n = sum(1 for k in CRAWLER_ORDER if os.path.isdir(os.path.join(c, CRAWLERS[k]["repo"])))
            if n > best_n:
                best, best_n = c, n
        except Exception:  # noqa: BLE001
            continue
    return best if best_n > 0 else (explicit or "")


def repo_dir(root: str, key: str) -> str:
    return os.path.join(root, CRAWLERS[key]["repo"]) if root else ""


def _load_engine(key: str, root: str, timeout_s: float = 20.0):
    """Import + instantiate one crawler engine; cached per process."""
    if key in _ENGINE_CACHE:
        return _ENGINE_CACHE[key][0], _ENGINE_CACHE[key][1]
    if key in _ENGINE_ERRORS:
        raise RuntimeError(_ENGINE_ERRORS[key])
    info = CRAWLERS[key]
    rdir = repo_dir(root, key)
    src = os.path.join(rdir, "src")
    if not os.path.isdir(src):
        msg = "未找到 %s（root=%s）" % (info["repo"], root or "?")
        _ENGINE_ERRORS[key] = msg
        raise RuntimeError(msg)
    try:
        if src not in sys.path:
            sys.path.insert(0, src)
        mod = importlib.import_module(info["module"] + ".engine")
        cfg_mod = importlib.import_module(info["module"] + ".config")
        cfg = cfg_mod.load_config()
        try:
            cur = float(cfg.get("job_timeout_s", timeout_s))
            cfg["job_timeout_s"] = max(5.0, min(cur, float(timeout_s)))
        except Exception:  # noqa: BLE001
            pass
        cls = getattr(mod, info["cls"])
        eng = cls(cfg, logger=lambda *_a, **_k: None)
        _ENGINE_CACHE[key] = (eng, cfg, rdir)
        return eng, cfg
    except Exception as exc:  # noqa: BLE001
        msg = "%s 加载失败：%s" % (info["repo"], exc)
        _ENGINE_ERRORS[key] = msg
        raise


def probe(root: str) -> Dict[str, Any]:
    root = resolve_root(root)
    out: Dict[str, Any] = {"root": root, "crawlers": []}
    for key in CRAWLER_ORDER:
        lab = CRAWLERS[key]["label"]
        item: Dict[str, Any] = {"key": key, "label": lab, "available": False, "version": "", "detail": ""}
        try:
            eng, cfg = _load_engine(key, root, 20.0)
            info = eng.info() if hasattr(eng, "info") else {}
            health = eng.health() if hasattr(eng, "health") else {}
            ready = True
            for f in ("backend_ready", "worker_available", "ffmpeg_available"):
                if f in health and health.get(f) is False:
                    ready = False
            status = str(health.get("status", "ready"))
            item["available"] = bool(ready or status == "ready")
            item["version"] = str(info.get("backend_version") or info.get("version") or "")
            item["detail"] = "%s %s" % (str(info.get("backend") or ""), item["version"])
        except Exception as exc:  # noqa: BLE001
            item["detail"] = str(exc)
        out["crawlers"].append(item)
    out["ok"] = any(c["available"] for c in out["crawlers"])
    return out


# ----------------------------------------------------------------------- helpers
def _host(url: str) -> str:
    try:
        return (urllib.parse.urlparse(url).hostname or "").lower()
    except Exception:  # noqa: BLE001
        return ""


def _abs_url(base: str, href: str) -> str:
    try:
        u = urllib.parse.urljoin(base, href.strip())
        p = urllib.parse.urlparse(u)
        if p.scheme not in ("http", "https"):
            return ""
        return u
    except Exception:  # noqa: BLE001
        return ""


def strip_html(html: str, limit: int = 4000) -> str:
    if not html:
        return ""
    t = TAG_RE.sub(" ", html)
    t = t.replace("&nbsp;", " ").replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">").replace("&#39;", "'").replace("&quot;", '"')
    t = WS_RE.sub(" ", t)
    t = re.sub(r"\n+", "\n", t)
    t = t.strip()
    return t[:limit]


def extract_links(base: str, html: str) -> List[Dict[str, str]]:
    links: List[Dict[str, str]] = []
    seen = set()
    if not html:
        return links
    for m in HREF_RE.finditer(html):
        u = _abs_url(base, m.group(1))
        if not u or u in seen:
            continue
        anchor = strip_html(m.group(2), 120).strip()
        seen.add(u)
        links.append({"url": u, "anchor": anchor, "base": base})
    return links


def _norm_seeds(request: Dict[str, Any], site: str) -> List[Dict[str, str]]:
    seeds: List[Dict[str, str]] = []
    seen = set()
    site = (site or "").strip().lower()
    if site:
        if not site.startswith("http"):
            site = "https://" + site.strip("/") + "/"
        seeds.append({"title": site, "url": site, "engine": "site", "snippet": ""})
        seen.add(site)
    raw = request.get("seeds") or []
    if isinstance(raw, list):
        for s in raw:
            if not isinstance(s, dict):
                continue
            u = str(s.get("url") or "").strip()
            if not u.startswith("http") or u in seen:
                continue
            seen.add(u)
            seeds.append({
                "title": str(s.get("title") or ""),
                "url": u, "engine": str(s.get("engine") or ""), "snippet": str(s.get("snippet") or ""),
            })
    return seeds


def _infer_target(query: str, intent: str, result_types: List[str]) -> str:
    it = (intent or "").strip().lower()
    if it in ("movie", "video", "file", "software", "doc", "info", "image"):
        if it == "doc":
            return "doc"
        if it == "software":
            return "software"
        if it == "file":
            return "file"
        if it in ("movie", "video"):
            return "movie" if it == "movie" else "video"
        if it == "info":
            return "info"
    types = [str(t).lower() for t in (result_types or [])]
    ql = (query or "").lower()
    if "magnet" in types or any(k in ql for k in ("磁力", "torrent", "种子", "电影", "1080p", "4k", "蓝光")):
        return "movie"
    if "video" in types or any(k in ql for k in ("视频", "b站", "youtube", "教程")):
        return "video"
    if "image" in types or any(k in ql for k in IMAGE_KW):
        return "image"
    if any(k in ql for k in ("pdf", "论文", "文档", "手册", "规范", "资料")):
        return "doc"
    if any(k in ql for k in ("软件", "下载", "exe", "安装包", "apk")):
        return "software"
    if "file" in types or any(k in ql for k in ("文件", "zip", "rar")):
        return "file"
    return "info"


def _target_label(t: str) -> str:
    return {
        "movie": "影视资源（找片源 / 下载链接）",
        "video": "视频（找视频页与可下载格式）",
        "file": "文件 / 资源（找可下载文件）",
        "software": "软件（找下载地址与安装包）",
        "doc": "文档 / 资料（正文抽取）",
        "image": "图片（从页面提取图片链接）",
        "info": "信息（抓取 1–2 级页面摘要与链接）",
    }.get(t, t)


def _human_size(n: int) -> str:
    try:
        n = float(n)
    except Exception:  # noqa: BLE001
        return ""
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if n < 1024 or unit == "TB":
            return ("%.0f %s" if unit == "B" else "%.1f %s") % (n, unit)
        n /= 1024.0
    return ""


def _domain_matches(host: str, patterns: Tuple[str, ...]) -> bool:
    return any(p in host for p in patterns)


def _interleave(a: str, b: str) -> str:
    """Return a snippet around keywords if found, else head."""
    text = re.sub(r"\s+", " ", (a or "")).strip()
    if not text:
        return ""
    low = text.lower()
    pos = -1
    for kw in (b or "").split():
        kw = kw.strip()
        if len(kw) < 2:
            continue
        p = low.find(kw.lower())
        if p >= 0:
            pos = p
            break
    if pos < 0:
        return text[:280]
    start = max(0, pos - 100)
    end = min(len(text), pos + 220)
    return ("…" if start > 0 else "") + text[start:end] + ("…" if end < len(text) else "")


def _probe_url(url: str, timeout_s: float = 6.0) -> Tuple[bool, str, int, str]:
    """HEAD (fallback GET Range) to verify whether a direct link is downloadable."""
    if not url.lower().startswith("http"):
        return False, "", 0, ""
    headers = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) zSearchStudio/1.6 crawler-probe"}
    attempts = [("HEAD", {}), ("GET", {"Range": "bytes=0-1023"})]
    last_err = ""
    for method, extra in attempts:
        try:
            req = urllib.request.Request(url, method=method, headers={**headers, **extra})
            ctx = None
            if url.lower().startswith("https"):
                import ssl
                ctx = ssl.create_default_context()
                ctx.check_hostname = False
                ctx.verify_mode = ssl.CERT_NONE
            with urllib.request.urlopen(req, timeout=timeout_s, context=ctx) as resp:
                status = int(getattr(resp, "status", 0) or 0)
                ctype = str(resp.headers.get("Content-Type") or "")
                clen = str(resp.headers.get("Content-Length") or "")
                if method == "GET" and "Content-Range" in resp.headers:
                    cr = resp.headers.get("Content-Range", "")
                    m = re.search(r"/(\d+)$", cr)
                    if m:
                        clen = m.group(1)
                ok = status in (200, 206) and not ctype.lower().startswith("text/html")
                size = _human_size(int(clen)) if clen.isdigit() else ""
                note = "HTTP %d%s%s" % (status, (" · " + size) if size else "", (" · " + ctype.split(";")[0]) if ctype else "")
                if ok:
                    return True, note, int(clen) if clen.isdigit() else 0, ctype
                last_err = note
                if method == "GET":
                    break
        except Exception as exc:  # noqa: BLE001
            last_err = str(exc)[:120]
    return False, last_err, 0, ""


# ------------------------------------------------------------------ item makers
def _mk_item(engine: str, title: str, url: str, snippet: str = "", *, kind: str = "web",
             level: int = 1, parent: str = "", magnet: str = "", infohash: str = "",
             size: str = "", excerpt: str = "", page_title: str = "",
             downloadable: Optional[bool] = None, download_note: str = "") -> Dict[str, Any]:
    it: Dict[str, Any] = {
        "title": (title or url or "")[:220],
        "url": url,
        "snippet": re.sub(r"\s+", " ", snippet or "")[:600],
        "excerpt": re.sub(r"\s+", " ", excerpt or snippet or "")[:800],
        "engine": engine,
        "kind": kind,
        "magnet": magnet,
        "infohash": infohash,
        "size": size,
        "page_title": page_title[:160] if page_title else "",
        "crawl_level": int(level),
        "parent_url": parent,
        "downloadable": downloadable,
        "download_note": download_note,
    }
    return it


class Collector:
    """Thread-safe uniq store for crawl items + download hits."""

    def __init__(self) -> None:
        self.lock = threading.Lock()
        self.items: List[Dict[str, Any]] = []
        self.seen: set = set()

    def add(self, it: Dict[str, Any]) -> bool:
        url = (it.get("url") or "").strip()
        mag = (it.get("magnet") or "").strip()
        ih = (it.get("infohash") or "").strip().lower()
        if not url and not mag:
            return False
        key = (mag.lower() if mag else url.rstrip("/")).lower()
        if ih:
            key = "ih:" + ih
        alt = ("ih:" + ih) if ih else ""
        with self.lock:
            if key in self.seen or (alt and alt in self.seen):
                return False
            self.seen.add(key)
            if alt:
                self.seen.add(alt)
            if len(self.items) >= 90:
                return False
            self.items.append(it)
            return True


# ------------------------------------------------------------- shared scanning
def find_downloads(text: str, base_url: str, keyword_hint: str, engine: str,
                   targets: List[Dict[str, str]], level: int) -> List[Dict[str, Any]]:
    """Scan page text (or raw HTML) for magnet / ed2k / thunder / direct-download links."""
    out: List[Dict[str, Any]] = []
    if not text:
        return out
    page_title = ""

    # magnet links
    seen_m = set()
    for m in MAGNET_RE.finditer(text):
        mag = m.group(0).rstrip('.,)')
        low = mag.lower()
        if low in seen_m:
            continue
        seen_m.add(low)
        mm = re.search(r"btih:([A-Za-z0-9]+)", mag, re.I)
        ih = mm.group(1) if mm else ""
        dn = re.search(r"[?&]dn=([^&]+)", mag)
        name = urllib.parse.unquote_plus(dn.group(1)) if dn else ""
        ctx = _interleave(text[max(0, m.start() - 400):m.start()], keyword_hint) or name or "磁力链接"
        label = name or (page_title if page_title else "") or "磁力资源"
        title = "磁力下载：" + (name if name else label)
        out.append(_mk_item(
            engine, title, mag, "找到磁力链接，可交给下载器：" + (name or ih)[:160],
            kind="magnet", level=level, parent=base_url, magnet=mag, infohash=ih,
            size="", excerpt=ctx, page_title=page_title,
            downloadable=True, download_note="磁力链接（可直接交给下载器）"))
    # ed2k / thunder
    for kind_lbl, rx in (("ed2k", ED2K_RE), ("thunder", THUNDER_RE)):
        for m in rx.finditer(text):
            u = m.group(0).rstrip('.,)')
            out.append(_mk_item(
                engine, ("电驴链接：" if kind_lbl == "ed2k" else "迅雷链接：") + u[:80], u,
                "找到 " + kind_lbl + " 下载链接，可交给下载器", kind="web", level=level, parent=base_url,
                excerpt=_interleave(text[max(0, m.start() - 300):m.start()], keyword_hint),
                downloadable=True, download_note=kind_lbl + " 下载链接（直接可用）"))
    # direct URLs with download ext
    seen_u = set()
    for m in URL_RE.finditer(text):
        u = m.group(0).rstrip('.,)')
        low = u.lower().split("?")[0].split("#")[0]
        if not low.endswith(DOWNLOAD_EXTS) or u in seen_u:
            continue
        seen_u.add(u)
        ext = os.path.splitext(low)[1]
        ctx = _interleave(text[max(0, m.start() - 300):m.start() + 120], keyword_hint)
        out.append(_mk_item(
            engine, "直链下载：" + os.path.basename(urllib.parse.urlparse(u).path)[:100] + " " + ext,
            u, "找到可下载文件直链（" + ext + "）：" + u[:200], kind="web", level=level,
            parent=base_url, excerpt=ctx, downloadable=None, download_note="待验证（crawler 探测）"))
        if len(out) > 40:
            break
    return out


def _collect_page(html: str, base_url: str, links_out: List[Dict[str, str]], text_out: List[str],
                  level: int) -> None:
    if not html:
        return
    links_out.extend(extract_links(base_url, html))
    txt = strip_html(html, 6000)
    if txt:
        text_out.append(txt)


def _html_extras(ctx: Dict[str, Any], html: str, base_url: str, level: int,
                 engine: str, out: List[Dict[str, Any]]) -> None:
    """Find magnet/ed2k/direct links in raw HTML (hrefs survive only in raw HTML)."""
    if not html:
        return
    for it in find_downloads(html, base_url, ctx["keyword_hint"], engine, [], level):
        out.append(it)
    for l in extract_links(base_url, html):
        u = l["url"]
        low = u.lower().split("?")[0].split("#")[0]
        if low.endswith(DOWNLOAD_EXTS):
            out.append(_mk_item(
                engine, "页面下载链接：" + (os.path.basename(urllib.parse.urlparse(u).path) or u)[:100],
                u, "从页面提取的下载链接（%s）" % os.path.splitext(low)[1], kind="web",
                level=level, parent=base_url, excerpt=(l.get("anchor") or "")[:300],
                downloadable=None, download_note="页面下载直链（待验证）"))


# ------------------------------------------------------------------ crawler jobs
def _job_ztrafilatura(ctx: Dict[str, Any], urls: List[str], level: int) -> List[Dict[str, Any]]:
    eng, _cfg = _load_engine("ztrafilatura", ctx["root"], ctx["timeout_s"])
    out: List[Dict[str, Any]] = []
    for u in urls[: ctx["max_pages"]]:
        try:
            r = eng.extract({"url": u, "output_format": "txt", "with_metadata": True,
                             "timeout_s": ctx["timeout_s"]})
        except Exception as exc:  # noqa: BLE001
            log("ztrafilatura 失败 %s：%s" % (u[:80], exc))
            continue
        items = r.get("items") if isinstance(r, dict) else None
        if not isinstance(items, list):
            items = [r] if isinstance(r, dict) else []
        for it in items:
            if not isinstance(it, dict) or it.get("ok") is False:
                continue
            txt = str(it.get("text") or it.get("markdown") or it.get("plain") or "")
            title = str(it.get("title") or it.get("sitename") or _host(u))
            snip = _interleave(txt, ctx["keyword_hint"])
            if not snip:
                continue
            out.append(_mk_item("ztrafilatura", title, str(it.get("url") or u), snip,
                                kind="web", level=level, parent=u, excerpt=txt[:600],
                                page_title=title))
            ctx["text_bag"].append((txt, str(it.get("url") or u), title, level))
    return out


def _job_zcrawl(ctx: Dict[str, Any], seeds: List[Dict[str, str]], level: int) -> List[Dict[str, Any]]:
    eng, _cfg = _load_engine("zcrawl", ctx["root"], ctx["timeout_s"])
    out: List[Dict[str, Any]] = []
    for u in [s["url"] for s in seeds[:2]]:
        try:
            r = eng.fetch({"url": u, "timeout_s": ctx["timeout_s"]})
        except Exception as exc:  # noqa: BLE001
            log("zcrawl 失败 %s：%s" % (u[:80], exc))
            continue
        html = str(r.get("html") or "")
        title = str(r.get("title") or _host(u))
        txt = strip_html(html, 5000)
        ctx["links"].extend(extract_links(u, html))
        if txt:
            ctx["text_bag"].append((txt, u, title, level))
        snip = _interleave(txt, ctx["keyword_hint"]) or txt[:200]
        if snip:
            out.append(_mk_item("zcrawl", title, u, snip, kind="web", level=level,
                                parent=u, excerpt=txt[:600], page_title=title,
                                download_note="页面抓取成功（HTML %d 字节）" % len(html)))
        _html_extras(ctx, html, u, level, "zcrawl", out)
    return out


def _job_zscrapling(ctx: Dict[str, Any], seeds: List[Dict[str, str]], level: int) -> List[Dict[str, Any]]:
    eng, _cfg = _load_engine("zscrapling", ctx["root"], ctx["timeout_s"])
    out: List[Dict[str, Any]] = []
    urls = [s["url"] for s in seeds[1:3]] if len(seeds) > 1 else [s["url"] for s in seeds[:1]]
    for u in urls:
        try:
            r = eng.fetch({"url": u, "timeout_s": ctx["timeout_s"]})
        except Exception as exc:  # noqa: BLE001
            log("zscrapling 失败 %s：%s" % (u[:80], exc))
            continue
        html = str(r.get("html") or "")
        title = str(r.get("title") or _host(u))
        txt = strip_html(html, 5000)
        ctx["links"].extend(extract_links(u, html))
        if txt:
            ctx["text_bag"].append((txt, u, title, level))
        snip = _interleave(txt, ctx["keyword_hint"]) or txt[:200]
        if snip:
            out.append(_mk_item("zscrapling", title, u, snip, kind="web", level=level,
                                parent=u, excerpt=txt[:600], page_title=title,
                                download_note="页面抓取成功（HTML %d 字节）" % len(html)))
        _html_extras(ctx, html, u, level, "zscrapling", out)
    return out


def _job_zcolly(ctx: Dict[str, Any], seeds: List[Dict[str, str]], depth: int) -> List[Dict[str, Any]]:
    eng, _cfg = _load_engine("zcolly", ctx["root"], ctx["timeout_s"])
    out: List[Dict[str, Any]] = []
    urls = [s["url"] for s in seeds[:3]]
    if not urls:
        return out
    try:
        params = {
            "start_urls": urls, "max_depth": max(1, min(2, depth)),
            "max_pages": max(2, min(20, ctx["max_pages"])), "same_domain": True,
            "parallelism": 3, "timeout_ms": int(ctx["timeout_s"] * 1000),
            "delay_ms": 50,
        }
        r = eng.crawl(params)
    except Exception as exc:  # noqa: BLE001
        log("zcolly 失败：%s" % exc)
        return out
    pages = r.get("pages") if isinstance(r, dict) else None
    if not isinstance(pages, list):
        pages = []
    for pg in pages:
        if not isinstance(pg, dict):
            continue
        u = str(pg.get("url") or "")
        if not u:
            continue
        title = str(pg.get("title") or _host(u))
        exc = str(pg.get("text_excerpt") or "")
        snip = _interleave(exc, ctx["keyword_hint"]) or exc[:280]
        lv = int(pg.get("depth") or 0) + 1
        out.append(_mk_item("zcolly", title, u, snip, kind="web", level=lv, parent=urls[0],
                            excerpt=exc[:500], page_title=title,
                            download_note="站内抓取 · 深度 %d · HTTP %s" % (lv, pg.get("status") or "?")))
        if exc:
            ctx["text_bag"].append((exc, u, title, lv))
    return out


def _job_zkatana(ctx: Dict[str, Any], seeds: List[Dict[str, str]], depth: int) -> List[Dict[str, Any]]:
    eng, _cfg = _load_engine("zkatana", ctx["root"], ctx["timeout_s"])
    out: List[Dict[str, Any]] = []
    urls = [s["url"] for s in seeds[:2]]
    if not urls:
        return out
    dur = int(max(5, min(25, ctx["timeout_s"])))
    try:
        r = eng.crawl({
            "url": urls[0], "depth": max(1, min(2, depth)),
            "max_pages": max(4, min(40, ctx["max_pages"] * 2)), "duration_s": dur,
            "concurrency": 5, "rate_limit": 25, "timeout_s": 8, "retries": 1,
        })
    except Exception as exc:  # noqa: BLE001
        log("zkatana 失败：%s" % exc)
        return out
    items = r.get("items") if isinstance(r, dict) else None
    if not isinstance(items, list):
        items = []
    endpoints: List[str] = []
    for it in items:
        if not isinstance(it, dict):
            continue
        u = str(it.get("url") or it.get("endpoint") or "")
        if not u.startswith("http"):
            continue
        endpoints.append(u)
        lv = 2 if _in_follow_candidates(u, "", ctx) else 1
        ctx["links"].append({"url": u, "anchor": str(it.get("tag") or ""), "base": urls[0]})
        if _in_follow_candidates(u, "", ctx) or str(it.get("category") or "") in ("file", "image", "document"):
            ext = os.path.splitext(urllib.parse.urlparse(u).path.lower())[1]
            kind = "image" if ext in IMAGE_EXTS else "web"
            note = "zKatana 端点发现（深度 %d · %s）" % (lv, it.get("category") or "endpoint")
            out.append(_mk_item("zkatana", "发现链接：" + (os.path.basename(urllib.parse.urlparse(u).path) or u)[:120],
                                u, note + "：" + u[:200], kind=kind, level=lv, parent=urls[0],
                                download_note=note))
    log("zkatana 发现端点 %d 个（其中候选下载/媒体链接 %d 个）" % (len(endpoints), len(out)))
    return out


def _job_zytdlp(ctx: Dict[str, Any], seeds: List[Dict[str, str]], target: str) -> List[Dict[str, Any]]:
    eng, _cfg = _load_engine("zytdlp", ctx["root"], ctx["timeout_s"])
    out: List[Dict[str, Any]] = []
    if target not in ("movie", "video"):
        return out
    vu = [s["url"] for s in seeds if _domain_matches(_host(s["url"]), VIDEO_HOSTS)]
    if vu:
        for u in vu[:2]:
            try:
                r = eng.lookup({"url": u, "timeout_s": min(40, ctx["timeout_s"] + 10)})
            except Exception as exc:  # noqa: BLE001
                log("zytdlp lookup 失败 %s：%s" % (u[:80], exc))
                continue
            arr = r.get("items") if isinstance(r, dict) else None
            if not isinstance(arr, list):
                arr = []
            for it in arr:
                if not isinstance(it, dict) or it.get("ok") is False:
                    continue
                title = str(it.get("title") or it.get("fulltitle") or u)
                webpage = str(it.get("webpage_url") or it.get("original_url") or u)
                dur = it.get("duration")
                up = str(it.get("uploader") or it.get("channel") or "")
                snip = "视频页：%s%s%s" % (title, (" · UP " + up) if up else "", (" · %ss" % int(dur)) if isinstance(dur, (int, float)) else "")
                out.append(_mk_item("zytdlp", title, webpage, snip, kind="web", level=1,
                                    parent=u, excerpt=snip, page_title=title,
                                    download_note="zYtDlp 识别为可解析视频（有可下载格式）"))
                out[-1]["has_formats"] = True
        return out
    # No video-platform seed: try bilingual search via yt-dlp (best effort)
    q = ctx["query"]
    if not q:
        return out
    prefix = "bilisearch" if re.search(r"[\u4e00-\u9fff]", q) else "ytsearch"
    try:
        r = eng.search({"query": q, "prefix": prefix, "limit": 5, "timeout_s": min(40, ctx["timeout_s"] + 10)})
    except Exception as exc:  # noqa: BLE001
        log("zytdlp search 失败：%s" % exc)
        return out
    arr = r.get("items") if isinstance(r, dict) else None
    if not isinstance(arr, list):
        arr = []
    for it in arr:
        if not isinstance(it, dict) or it.get("ok") is False:
            continue
        webpage = str(it.get("webpage_url") or it.get("url") or "")
        if not webpage:
            continue
        title = str(it.get("title") or webpage)
        dur = it.get("duration")
        snip = "yt-dlp 搜索命中：%s%s" % (title, (" · %ss" % int(dur)) if isinstance(dur, (int, float)) else "")
        out.append(_mk_item("zytdlp", title, webpage, snip, kind="web", level=1, parent="",
                            excerpt=snip, page_title=title, download_note="yt-dlp 视频搜索命中"))
    return out


def _job_image_extract(ctx: Dict[str, Any], seeds: List[Dict[str, str]]) -> List[Dict[str, Any]]:
    """Extract image URLs from seed pages (uses zcrawl/zscrapling HTML if available, else urllib)."""
    out: List[Dict[str, Any]] = []
    seen = set()
    for s in seeds[:3]:
        u = s["url"]
        html = ""
        for key in ("zcrawl", "zscrapling"):
            if key not in ctx["enabled"]:
                continue
            try:
                eng, _cfg = _load_engine(key, ctx["root"], ctx["timeout_s"])
                r = eng.fetch({"url": u, "timeout_s": ctx["timeout_s"]})
                html = str(r.get("html") or "")
                if html:
                    break
            except Exception:  # noqa: BLE001
                continue
        if not html:
            try:
                req = urllib.request.Request(u, headers={"User-Agent": "Mozilla/5.0 zSearchStudio crawler"})
                with urllib.request.urlopen(req, timeout=ctx["timeout_s"]) as resp:
                    html = resp.read(400000).decode("utf-8", "replace")
            except Exception:  # noqa: BLE001
                continue
        for m in IMG_RE.finditer(html):
            img = _abs_url(u, m.group(1))
            if not img or img in seen:
                continue
            if not img.lower().split("?")[0].endswith(IMAGE_EXTS):
                continue
            seen.add(img)
            if len(out) >= 12:
                break
            out.append(_mk_item("zcrawl" if "zcrawl" in ctx["enabled"] else "zscrapling",
                                "页面图片：" + os.path.basename(urllib.parse.urlparse(img).path)[:60],
                                img, "从 %s 提取的图片" % _host(u), kind="image", level=1,
                                parent=u, download_note="图片链接（来自页面 %s）" % _host(u)))
        if len(out) >= 12:
            break
    return out


# ------------------------------------------------------------------ follow logic
def _keywords_for(target: str) -> List[str]:
    if target in ("movie", "video"):
        return list(MOVIE_KW) + ["play", "player", "stream", "m3u8", "在线播放", "片源", "资源"]
    if target in ("file", "software"):
        return list(FILE_KW) + ["download", "file", "获取", "地址"]
    if target == "image":
        return list(IMAGE_EXTS) + ["图片", "壁纸", "photo", "gallery"]
    if target == "doc":
        return ["pdf", "doc", "文档", "论文", "手册", "规范", "readme", "wiki"]
    return []


def _in_follow_candidates(url: str, anchor: str, ctx: Dict[str, Any]) -> bool:
    low = (url + " " + anchor).lower()
    for kw in ctx["follow_keywords"]:
        if kw and kw.lower() in low:
            return True
    low_path = urllib.parse.urlparse(url).path.lower()
    if low_path.endswith(DOWNLOAD_EXTS) or low_path.endswith(IMAGE_EXTS):
        return True
    if any(seg in low_path for seg in ("/download", "/down", "/play", "/torrent", "/magnet")):
        return True
    return False


def _pick_follow_links(links: List[Dict[str, str]], ctx: Dict[str, Any], limit: int) -> List[str]:
    scored: List[Tuple[int, str]] = []
    merged: Dict[str, str] = {}
    order_u: List[str] = []
    for l in links:
        u = (l.get("url") or "").strip()
        if not u:
            continue
        a = (l.get("anchor") or "").strip()
        if u not in merged:
            merged[u] = a
            order_u.append(u)
        elif len(a) > len(merged[u]):
            merged[u] = a
    seed_hosts = {_host(s["url"]) for s in ctx["seeds"]}
    seen = set()
    for u in order_u:
        if u in seen:
            continue
        seen.add(u)
        anchor = merged.get(u, "")
        low = (u + " " + anchor).lower()
        score = 0
        if _in_follow_candidates(u, anchor, ctx):
            score += 5
        for kw in ctx["keyword_hint"].split():
            if len(kw) >= 2 and kw.lower() in low:
                score += 2
        if _host(u) in seed_hosts:
            score += 1
        if score >= 2:
            scored.append((score, u))
    scored.sort(key=lambda x: -x[0])
    out: List[str] = []
    for _sc, u in scored:
        if _in_follow_candidates(u, "", ctx) or (len(out) < limit // 2):
            out.append(u)
        if len(out) >= limit:
            break
    return out


# -------------------------------------------------------------- orchestration
def run_request(request: Dict[str, Any]) -> Dict[str, Any]:
    t0 = time.time()
    _emitted_logs.clear()
    opts = request.get("options") if isinstance(request.get("options"), dict) else {}
    query = str(request.get("query") or "").strip()
    intent = str(request.get("intent") or "").strip().lower()
    result_types = request.get("result_types") if isinstance(request.get("result_types"), list) else []
    site = str(request.get("site") or "").strip()
    depth = max(1, min(2, int(opts.get("depth", 2) or 2)))
    max_pages = max(2, min(30, int(opts.get("max_pages", 6) or 6)))
    timeout_s = max(5.0, min(90.0, float(opts.get("timeout_s", 20) or 20)))
    download_probe = bool(opts.get("download_probe", True))
    root = resolve_root(str(opts.get("crawler_root") or ""))
    want = [k for k in (request.get("crawlers") or []) if k in CRAWLERS]
    if not want:
        want = list(CRAWLER_ORDER)

    target = _infer_target(query, intent, result_types)
    seeds = _norm_seeds(request, site)
    follow_keywords = opts.get("follow_keywords") if isinstance(opts.get("follow_keywords"), list) else []
    kws = [str(k) for k in follow_keywords] if follow_keywords else _keywords_for(target)
    hint_terms: List[str] = []
    for t in ([query] if query else []) + [k for k in kws if len(k) >= 2][:20]:
        t = t.strip()
        if t and t not in hint_terms:
            hint_terms.append(t)
    keyword_hint = " ".join(hint_terms)

    # availability check
    available: Dict[str, bool] = {}
    details: Dict[str, str] = {}
    for k in CRAWLER_ORDER:
        try:
            eng, _cfg = _load_engine(k, root, min(timeout_s, 20.0))
            health = eng.health() if hasattr(eng, "health") else {}
            ok = True
            for f in ("backend_ready", "worker_available"):
                if f in health and health.get(f) is False:
                    ok = False
            if str(health.get("status", "ready")) == "degraded":
                ok = False
            available[k] = ok
            details[k] = "ready" if ok else str(health.get("status") or "degraded")
        except Exception as exc:  # noqa: BLE001
            available[k] = False
            details[k] = str(exc)
    enabled = [k for k in want if available.get(k)]

    ctx: Dict[str, Any] = {
        "root": root, "enabled": enabled, "query": query, "target": target,
        "depth": depth, "max_pages": max_pages, "timeout_s": timeout_s,
        "download_probe": download_probe, "follow_keywords": kws,
        "keyword_hint": keyword_hint, "seeds": seeds, "links": [],
        "text_bag": [], "stats": [],
    }
    collector = Collector()
    unavailable = {k: details.get(k, "disabled") for k in want if not available.get(k)}

    if not enabled:
        return {
            "ok": False, "bridge_version": BRIDGE_VERSION, "target": target,
            "plan": {"label": _target_label(target), "crawlers": [], "levels": depth,
                     "strategy": "未找到可用的 Z 系爬虫（crawler_root=%s）" % (root or "?")},
            "elapsed_ms": int((time.time() - t0) * 1000),
            "logs": _emitted_logs + ["未找到可用的 Z 系爬虫：root=%s" % (root or "?")],
            "stats": [], "items": [], "downloads": [], "unavailable": unavailable,
        }

    stats_lock = threading.Lock()

    def run_job(key: str, fn: Callable[[], List[Dict[str, Any]]]) -> None:
        jt = time.time()
        ok = True
        note = ""
        items: List[Dict[str, Any]] = []
        try:
            items = fn() or []
        except Exception as exc:  # noqa: BLE001
            ok = False
            note = str(exc)[:160]
            log("%s 执行失败：%s" % (CRAWLERS[key]["label"], note))
        n_new = 0
        for it in items:
            it.setdefault("engine", key)
            if collector.add(it):
                n_new += 1
        ms = int((time.time() - jt) * 1000)
        with stats_lock:
            ctx["stats"].append({
                "crawler": key, "label": CRAWLERS[key]["label"], "ok": ok,
                "items": len(items), "new": n_new, "ms": ms, "note": note,
            })
        log("%s 完成：产出 %d 条（新增 %d 条，%dms）%s" % (
            CRAWLERS[key]["label"], len(items), n_new, ms, (" · " + note) if note else ""))

    # ---- Level 1 planning: which crawler does what for this target ----
    plan_tasks: List[Tuple[str, Callable[[], List[Dict[str, Any]]]]] = []
    if seeds:
        if "ztrafilatura" in enabled and target in ("info", "doc", "software", "file", "image"):
            plan_tasks.append(("ztrafilatura", lambda: _job_ztrafilatura(ctx, [s["url"] for s in seeds[:4]], 1)))
        if "zcolly" in enabled:
            plan_tasks.append(("zcolly", lambda: _job_zcolly(ctx, seeds, depth)))
        if "zkatana" in enabled:
            plan_tasks.append(("zkatana", lambda: _job_zkatana(ctx, seeds, depth)))
        if "zcrawl" in enabled and target in ("movie", "video", "file", "software", "image", "doc", "info"):
            plan_tasks.append(("zcrawl", lambda: _job_zcrawl(ctx, seeds, 1)))
        if "zscrapling" in enabled and (len(seeds) > 1 or target in ("info", "doc")):
            plan_tasks.append(("zscrapling", lambda: _job_zscrapling(ctx, seeds, 1)))
    if "zytdlp" in enabled and target in ("movie", "video"):
        plan_tasks.append(("zytdlp", lambda: _job_zytdlp(ctx, seeds, target)))
    if "ztrafilatura" in enabled and not seeds:
        plan_tasks.append(("ztrafilatura", lambda: []))

    plan_names = [k for k, _ in plan_tasks]
    logs_plan = "目标：%s；启用爬虫：%s；深度 %d，最大页数 %d" % (
        _target_label(target), "、".join(CRAWLERS[k]["label"] for k in plan_names), depth, max_pages)
    log(logs_plan)

    # ---- Execute level-1 jobs concurrently with a global deadline ----
    deadline = time.time() + max(12.0, timeout_s + 8.0)
    threads: List[threading.Thread] = []
    for key, fn in plan_tasks:
        th = threading.Thread(target=run_job, args=(key, fn), daemon=True, name="zc_" + key)
        th.start()
        threads.append(th)
    for th in threads:
        remain = deadline - time.time()
        if remain <= 0:
            break
        th.join(remain)

    if all(th.is_alive() for th in threads) or (time.time() >= deadline):
        log("爬虫阶段到达总时限 %.0fs，先返回已完成的抓取结果" % (timeout_s + 8.0))

    # ---- Level 1 scanning: downloads / magnets in collected texts ----
    log("一级抓取汇总：链接 %d 个、正文页 %d 个" % (len(ctx["links"]), len(ctx["text_bag"])))
    text_bag = list(ctx["text_bag"])
    for txt, base, title, lv in text_bag:
        for it in find_downloads(txt, base, keyword_hint, "zcrawl" if "zcrawl" in enabled else "zcolly", collector.items, lv):
            collector.add(it)
    for l in ctx["links"]:
        u = l["url"]
        low = u.lower().split("?")[0].split("#")[0]
        if low.endswith(DOWNLOAD_EXTS):
            collector.add(_mk_item(
                "zkatana" if "zkatana" in enabled else ("zcolly" if "zcolly" in enabled else "zcrawl"),
                "发现下载链接：" + (os.path.basename(urllib.parse.urlparse(u).path) or u)[:100],
                u, "一级/二级链接中发现的可下载文件：" + u[:200], kind="web", level=1,
                parent=l.get("base", ""), excerpt=(l.get("anchor") or "")[:240],
                downloadable=None, download_note="链接发现的可下载文件（待验证）"))

    # ---- Image extraction path ----
    if target == "image" and seeds:
        for it in _job_image_extract(ctx, seeds):
            collector.add(it)

    # ---- Level 2: follow candidate links when depth >= 2 ----
    if depth >= 2 and (not collector.items or target in ("movie", "video", "file", "software", "doc", "info")):
        cand = _pick_follow_links(ctx["links"], ctx, min(6, max(2, max_pages // 2)))
        log("二级候选链接 %d 个%s" % (
            len(cand),
            ("：" + "、".join(_host(x) for x in cand[:4])) if cand else
            "（一级链接池未匹配到关键词/下载扩展名；样本：" +
            " ; ".join("%s [%s]" % (l.get("url", "")[:70], (l.get("anchor") or "")[:24]) for l in ctx["links"][:4]) + "）"))
        # also convert direct download links to items immediately
        for u in cand:
            low = u.lower().split("?")[0]
            if low.endswith(DOWNLOAD_EXTS):
                collector.add(_mk_item("zcolly" if "zcolly" in enabled else "zcrawl",
                                       "二级发现下载链接：" + os.path.basename(urllib.parse.urlparse(u).path)[:90],
                                       u, "二级页面发现的可下载文件直链：" + u[:200], kind="web",
                                       level=2, parent=seeds[0]["url"] if seeds else "",
                                       download_note="二级追踪发现的下载直链"))
        if cand:
            l2_plan: List[Tuple[str, str, Callable[[], List[Dict[str, Any]]]]] = []
            if "ztrafilatura" in enabled:
                l2_plan.append(("ztrafilatura", "zTrafilatura · 二级",
                                lambda: _job_ztrafilatura(ctx, cand, 2)))
            if "zcrawl" in enabled:
                l2_plan.append(("zcrawl", "zCrawl · 二级",
                                lambda: _job_zcrawl(ctx, [{"url": u, "title": "", "snippet": "", "engine": "crawler"} for u in cand[:2]], 2)))
            elif "zscrapling" in enabled:
                l2_plan.append(("zscrapling", "zScrapling · 二级",
                                lambda: _job_zscrapling(ctx, [{"url": u, "title": "", "snippet": "", "engine": "crawler"} for u in cand[:2]], 2)))
            l2_total = [0]
            l2_lock = threading.Lock()

            def run_l2(key: str, label: str, fn: Callable[[], List[Dict[str, Any]]]) -> None:
                jt = time.time()
                ok2 = True
                note2 = ""
                r2: List[Dict[str, Any]] = []
                try:
                    r2 = fn() or []
                except Exception as exc:  # noqa: BLE001
                    ok2 = False
                    note2 = str(exc)[:160]
                for it in r2:
                    it.setdefault("engine", key)
                    it["crawl_level"] = 2
                    collector.add(it)
                with l2_lock:
                    l2_total[0] += len(r2)
                with stats_lock:
                    ctx["stats"].append({
                        "crawler": key, "label": label, "ok": ok2, "items": len(r2),
                        "new": 0, "ms": int((time.time() - jt) * 1000), "note": note2 or "二级追踪",
                    })
                log("%s 完成：产出 %d 条" % (label, len(r2)))

            ths = []
            for key, label, fn in l2_plan:
                th = threading.Thread(target=run_l2, args=(key, label, fn), daemon=True, name="zc2_" + key)
                th.start()
                ths.append(th)
            for th in ths:
                th.join(max(10.0, timeout_s))
            log("二级追踪：候选链接 %d 个，产出 %d 条" % (len(cand), l2_total[0]))

        # scan any extra text found in level-2 extraction
        if len(ctx["text_bag"]) > len(text_bag):
            for txt, base, title, lv in ctx["text_bag"][len(text_bag):]:
                for it in find_downloads(txt, base, keyword_hint, "ztrafilatura", collector.items, 2):
                    collector.add(it)

        # video platform follow-up through zYtDlp for discovered video pages
        if "zytdlp" in enabled and target in ("movie", "video"):
            vlinks = [u for u in cand if _domain_matches(_host(u), VIDEO_HOSTS)][:2]
            for u in vlinks:
                try:
                    for it in _job_zytdlp(ctx, [{"url": u, "title": "", "snippet": "", "engine": "crawler"}], target):
                        collector.add(it)
                except Exception as exc:  # noqa: BLE001
                    log("zytdlp 二级失败：%s" % exc)

    # ---- Verify downloadability of direct links (only when probing enabled) ----
    items = collector.items
    direct = [it for it in items if it.get("kind") != "magnet" and it.get("downloadable") is None]
    # always re-check item URLs ending with download extensions
    direct = [it for it in direct if os.path.splitext(urllib.parse.urlparse(it["url"]).path.lower())[1] in DOWNLOAD_EXTS]
    if download_probe and direct:
        probe_list = direct[:8]

        def probe_one(it: Dict[str, Any]) -> None:
            ok, note, clen, ctype = _probe_url(it["url"], timeout_s=min(8.0, timeout_s / 2.0 + 2.0))
            if ok:
                it["downloadable"] = True
                it["download_note"] = "✔ 可下载：" + note
                if clen:
                    it["size"] = _human_size(clen)
                it["snippet"] = ("✔ 验证可下载（%s）：%s" % (note, it["url"]))[:600]
                it["title"] = "✔ 可下载：" + it["title"]
            else:
                it["downloadable"] = False
                it["download_note"] = "✘ 无法下载：" + (note or "探测失败")

        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:
            list(ex.map(probe_one, probe_list))
    elif not download_probe:
        for it in direct:
            it["download_note"] = "候选下载直链（未验证，下载探测已关闭）"

    # ---- sort: downloads first, then score by keyword hits, level ----
    def rank(it: Dict[str, Any]) -> Tuple[int, int, int, int]:
        dl = 1 if it.get("downloadable") is True else 0
        mag = 1 if it.get("kind") == "magnet" or it.get("magnet") else 0
        low = (it.get("title", "") + " " + it.get("url", "") + " " + it.get("snippet", "")).lower()
        hits = 0
        for kw in keyword_hint.split():
            if kw and kw.lower() in low:
                hits += 1
        lvl = int(it.get("crawl_level") or 1)
        return (dl, mag, hits, -lvl)

    items.sort(key=rank, reverse=True)

    downloads: List[Dict[str, Any]] = []
    for it in items:
        if it.get("downloadable") is True:
            downloads.append({
                "title": it.get("title", ""), "url": it.get("url", ""),
                "magnet": it.get("magnet", ""), "size": it.get("size", ""),
                "note": it.get("download_note", ""), "engine": it.get("engine", ""),
                "kind": it.get("kind", ""), "verified": True,
            })

    if downloads:
        log("找到 %d 个可确认下载的连接" % len(downloads))

    return {
        "ok": True,
        "bridge_version": BRIDGE_VERSION,
        "target": target,
        "plan": {
            "label": _target_label(target),
            "crawlers": plan_names,
            "levels": depth,
            "strategy": logs_plan,
        },
        "elapsed_ms": int((time.time() - t0) * 1000),
        "logs": list(_emitted_logs),
        "stats": ctx["stats"],
        "items": items,
        "downloads": downloads,
        "unavailable": unavailable,
        "root": root,
    }


# ------------------------------------------------------------------------ main
def main(argv: Optional[List[str]] = None) -> int:
    ap = argparse.ArgumentParser(description="ZSearch Studio Z-series crawler bridge")
    ap.add_argument("--probe", action="store_true", help="report crawler availability and exit")
    ap.add_argument("--root", default="", help="crawler suite directory")
    ap.add_argument("--request", default="", help="request JSON file")
    ap.add_argument("--out", default="", help="output JSON file")
    args = ap.parse_args(argv)

    if args.probe:
        data = probe(args.root)
        txt = json.dumps(data, ensure_ascii=False)
        if args.out:
            with open(args.out, "w", encoding="utf-8") as f:
                f.write(txt)
        else:
            sys.stdout.write(txt + "\n")
        return 0

    if not args.request:
        sys.stderr.write("missing --request\n")
        return 2
    try:
        with open(args.request, "r", encoding="utf-8-sig") as f:
            req = json.load(f)
    except Exception as exc:  # noqa: BLE001
        sys.stderr.write("bad request: %s\n" % exc)
        return 2

    try:
        result = run_request(req if isinstance(req, dict) else {})
    except Exception as exc:  # noqa: BLE001
        result = {
            "ok": False, "bridge_version": BRIDGE_VERSION,
            "error": "%s: %s" % (type(exc).__name__, exc),
            "logs": list(_emitted_logs) + ["bridge 异常：" + traceback.format_exc(limit=3)],
            "stats": [], "items": [], "downloads": [],
        }
    txt = json.dumps(result, ensure_ascii=False, default=str)
    if args.out:
        with open(args.out, "w", encoding="utf-8") as f:
            f.write(txt)
    else:
        sys.stdout.write(txt + "\n")
    return 0 if result.get("ok", True) else 1


if __name__ == "__main__":
    try:
        code = main()
    except SystemExit as exc:  # argparse
        code = int(exc.code or 0)
    sys.stdout.flush()
    sys.stderr.flush()
    # Daemon crawler threads may still be waiting on slow remote pages; never
    # keep ZSearch Studio waiting after the result has been written.
    os._exit(code)
