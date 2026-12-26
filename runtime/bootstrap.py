#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""ZSearch Studio 本地运行环境引导器（仅依赖 Python 标准库）。

职责（按顺序执行，输出 ``PROGRESS <0-100> <message>`` 供启动器界面读取）：

1. 部署随安装包自带的 Z-AgentHub 运行环境到本机应用数据目录并校验导入；
2. 启动本机 Z-AgentHub 运行时（默认 127.0.0.1:19200）并等待健康检查；
3. 检查本地大模型，没有则从魔搭社区（回退 HuggingFace 镜像）断点续传下载；
4. 检查/启动本地推理服务（llama.cpp，优先 Vulkan，回退 CPU；若本机已有
   可用推理服务则直接复用）；
5. 写入 ZSearch Studio 的本地模型配置，达到「打开即用」。

可独立在命令行运行，也可由 Lazarus 启动器通过标准输出进度驱动界面。
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

PROGRESS_PREFIX = "PROGRESS"
MODEL_FILE = "Qwen3-4B-Instruct-2507-Q8_0.gguf"
MODEL_ALIAS = "qwen3-4b-instruct-2507"
MODEL_SIZE = 4280404928
MODEL_URLS = [
    "https://modelscope.cn/models/lmstudio-community/Qwen3-4B-Instruct-2507-GGUF/resolve/master/" + MODEL_FILE,
    "https://hf-mirror.com/lmstudio-community/Qwen3-4B-Instruct-2507-GGUF/resolve/main/" + MODEL_FILE,
]
DEFAULT_ENGINES = [
    "bing", "so360", "quark", "github", "arxiv",
    "hackernews", "stackoverflow", "limetorrents", "magnet_meta",
]
HUB_PORT = 19200
LLM_PORT = 1234
LLM_PORT_FALLBACK = 12345


def emit(percent: int, message: str) -> None:
    text = " ".join(str(message).split())
    print(f"{PROGRESS_PREFIX} {max(0, min(100, int(percent)))} {text}", flush=True)


def http_json(url: str, timeout: float = 4.0, data: Optional[bytes] = None) -> Optional[Any]:
    try:
        req = urllib.request.Request(url, data=data, headers={"User-Agent": "ZSearchBootstrap/1.0"})
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return json.loads(resp.read().decode("utf-8", "replace"))
    except Exception:
        return None


def port_open(host: str, port: int, timeout: float = 2.0) -> bool:
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True
    except OSError:
        return False


def wait_for_http(url: str, seconds: float, proc: Optional[subprocess.Popen] = None) -> bool:
    deadline = time.time() + seconds
    while time.time() < deadline:
        if proc is not None and proc.poll() is not None:
            return False
        if http_json(url, timeout=2.0) is not None:
            return True
        time.sleep(0.5)
    return False


def load_json(path: Path) -> Optional[Dict[str, Any]]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else None
    except Exception:
        return None


def save_json(path: Path, data: Any) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(path)


class Bootstrap:
    def __init__(self, root: Path, state_dir: Path, *, check_only: bool = False,
                 download_only: bool = False, quiet: bool = False) -> None:
        self.root = root.resolve()
        self.state = state_dir.resolve()
        self.check_only = check_only
        self.download_only = download_only
        self.quiet = quiet
        self.logs = self.state / "logs"
        self.logs.mkdir(parents=True, exist_ok=True)
        self.log_path = self.logs / "bootstrap.log"
        self.result: Dict[str, Any] = {}
        self.python = Path(sys.executable).resolve()

    def log(self, message: str) -> None:
        line = f"[{time.strftime('%Y-%m-%d %H:%M:%S')}] {message}"
        try:
            with self.log_path.open("a", encoding="utf-8") as fh:
                fh.write(line + "\n")
        except OSError:
            pass
        if not self.quiet:
            print("LOG " + message, flush=True)

    # ------------------------------------------------------------------ runtime
    def deploy_agenthub(self) -> Path:
        src = self.root / "vendor" / "z-agenthub"
        dst = self.state / "z-agenthub"
        if not src.joinpath("src", "hub_server.py").exists():
            raise RuntimeError("安装包缺少内置 Z-AgentHub 运行环境：vendor/z-agenthub")
        marker = src / "SNAPSHOT.txt"
        want = marker.read_text(encoding="utf-8").strip() if marker.exists() else "1"
        got = (dst / "SNAPSHOT.txt").read_text(encoding="utf-8").strip() if (dst / "SNAPSHOT.txt").exists() else ""
        if got != want or not dst.joinpath("src", "hub_server.py").exists():
            if dst.exists() and got and got != want:
                shutil.rmtree(dst, ignore_errors=True)
            dst.mkdir(parents=True, exist_ok=True)
            for item in ("src", "requirements.txt", "LICENSE", "README.md", "z_agenthub.example.json"):
                s = src / item
                if not s.exists():
                    continue
                t = dst / item
                if t.exists():
                    if t.is_dir():
                        shutil.rmtree(t, ignore_errors=True)
                    else:
                        t.unlink()
                if s.is_dir():
                    shutil.copytree(s, t)
                else:
                    shutil.copy2(s, t)
            if marker.exists():
                shutil.copy2(marker, dst / "SNAPSHOT.txt")
            self.log(f"已部署内置 Z-AgentHub 运行环境到 {dst}")
        workspace = self.state / "workspace"
        workspace.mkdir(parents=True, exist_ok=True)
        cfg = load_json(dst / "z_agenthub.example.json") or {"version": 1}
        cfg.pop("search", None)
        cfg["workspace"] = str(workspace)
        dep = cfg.setdefault("deployment", {})
        dep["host"] = "127.0.0.1"
        dep["port"] = HUB_PORT
        dep["auth"] = {"enabled": False, "tokens": []}
        save_json(dst / "z_agenthub.json", cfg)
        # 安装环境自检：用内置 Python 编译全部运行时模块，不写字节码。
        check = subprocess.run(
            [str(self.python), "-c",
             "import sys; sys.path.insert(0, r'%s'); import hub_server, hub_runtime; print('OK')" % (dst / "src")],
            cwd=str(dst), capture_output=True, text=True, timeout=60,
        )
        if check.returncode != 0 or "OK" not in (check.stdout or ""):
            raise RuntimeError("Z-AgentHub 运行环境自检失败：" + (check.stderr or check.stdout or "")[-400:])
        self.log("Z-AgentHub 运行环境自检通过")
        return dst

    def start_agenthub(self, hub_dir: Path) -> bool:
        url = f"http://127.0.0.1:{HUB_PORT}/healthz"
        if port_open("127.0.0.1", HUB_PORT):
            ok = http_json(url, timeout=2.0) is not None
            self.log("Z-AgentHub 运行时已在本机运行" if ok else "端口 19200 已被其他程序占用")
            self.result["hub_url"] = f"http://127.0.0.1:{HUB_PORT}"
            self.result["hub_running"] = ok
            return ok
        if self.check_only or self.download_only:
            self.result["hub_url"] = f"http://127.0.0.1:{HUB_PORT}"
            self.result["hub_running"] = False
            return True
        out = (self.logs / "agenthub.log").open("a", encoding="utf-8")
        flags = 0x08000000 if os.name == "nt" else 0  # CREATE_NO_WINDOW
        creation = flags if os.name == "nt" else 0
        proc = subprocess.Popen(
            [str(self.python), str(hub_dir / "src" / "hub_server.py"),
             "--config", str(hub_dir / "z_agenthub.json"),
             "--no-auth", "--host", "127.0.0.1", "--port", str(HUB_PORT), "--quiet"],
            cwd=str(hub_dir), stdout=out, stderr=subprocess.STDOUT, creationflags=creation,
        )
        ok = wait_for_http(url, 20.0, proc)
        self.log("Z-AgentHub 运行时就绪" if ok else "Z-AgentHub 运行时启动超时（不阻塞搜索，可稍后重试）")
        self.result["hub_url"] = f"http://127.0.0.1:{HUB_PORT}"
        self.result["hub_running"] = ok
        self.result["hub_pid"] = proc.pid
        return ok

    # -------------------------------------------------------------------- model
    def local_model_candidates(self) -> List[Path]:
        cands: List[Path] = []
        env_model = os.environ.get("ZSEARCH_MODEL_PATH", "").strip()
        if env_model:
            cands.append(Path(env_model))
        cands.append(self.state / "models" / MODEL_FILE)
        home = Path.home()
        cands.append(home / ".lmstudio" / "models" / "Qwen" / "Qwen3-4B-Instruct-2507-GGUF" / MODEL_FILE.lower())
        cands.append(home / ".lmstudio" / "models" / "Qwen" / "Qwen3-4B-Instruct-2507-GGUF" /
                     "qwen3-4b-instruct-2507-Q8_0.gguf")
        cands.append(home / ".lmsstudio" / "models" / "lmstudio-community" / "Qwen3-4B-Instruct-2507-GGUF" / MODEL_FILE)
        # 兼容 LM Studio 的 lmstudio-community 目录命名
        cands.append(home / ".lmstudio" / "models" / "lmstudio-community" / "Qwen3-4B-Instruct-2507-GGUF" / MODEL_FILE)
        return cands

    def find_model(self) -> Optional[Path]:
        for path in self.local_model_candidates():
            try:
                if path.exists() and path.stat().st_size >= 100 * 1024 * 1024:
                    return path.resolve()
            except OSError:
                continue
        return None

    def ensure_model(self, confirmed: bool = False) -> Path:
        found = self.find_model()
        if confirmed and found is not None:
            self.log(f"复用本机已有模型：{found}")
            return found
        target = self.state / "models" / MODEL_FILE
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.exists() and target.stat().st_size >= MODEL_SIZE:
            self.log("本地模型已就绪")
            return target
        if self.check_only:
            return target
        last_error = ""
        for url in MODEL_URLS:
            try:
                self._download(url, target)
                if target.stat().st_size >= MODEL_SIZE:
                    self.log("本地模型下载完成并校验大小通过")
                    return target
                last_error = f"文件大小不足：{target.stat().st_size}"
            except Exception as exc:  # noqa: BLE001
                last_error = f"{type(exc).__name__}: {exc}"
                self.log(f"下载源失败：{url.split('/')[2]} -> {last_error}")
        raise RuntimeError("本地模型下载失败：" + last_error)

    def _download(self, url: str, target: Path) -> None:
        part = target.with_suffix(".part")
        have = part.stat().st_size if part.exists() else 0
        if have > MODEL_SIZE:
            part.unlink()
            have = 0
        headers = {"User-Agent": "ZSearchBootstrap/1.0"}
        if have:
            headers["Range"] = f"bytes={have}-"
        req = urllib.request.Request(url, headers=headers)
        with urllib.request.urlopen(req, timeout=60) as resp:
            status = getattr(resp, "status", 200)
            if status == 206:
                total = have + int(resp.headers.get("Content-Length") or (MODEL_SIZE - have))
                mode = "ab"
            else:
                have = 0
                total = int(resp.headers.get("Content-Length") or MODEL_SIZE)
                mode = "wb"
            self.log(f"开始下载模型（{total / 1048576:.0f} MB）：{url.split('/')[2]}")
            last_emit = 0.0
            done = have
            with part.open(mode) as fh:
                while True:
                    chunk = resp.read(1024 * 1024)
                    if not chunk:
                        break
                    fh.write(chunk)
                    done += len(chunk)
                    now = time.time()
                    if now - last_emit >= 1.0:
                        last_emit = now
                        pct = 10 + int(done * 70 / max(1, total))
                        emit(pct, f"正在下载本地模型 {done * 100 // max(1, total)}%（{done / 1048576:.0f}/{total / 1048576:.0f} MB）")
        if part.exists():
            if part.stat().st_size < MODEL_SIZE:
                raise RuntimeError(f"下载不完整：{part.stat().st_size}/{MODEL_SIZE}")
            if target.exists():
                target.unlink()
            part.replace(target)

    # ------------------------------------------------------------------ engine
    def bundled_llama(self) -> Optional[Path]:
        env_bin = os.environ.get("ZSEARCH_LLAMA_SERVER", "").strip()
        if env_bin and Path(env_bin).exists():
            return Path(env_bin)
        base = self.root / "runtime" / "llama"
        vulkan = base / "vulkan" / "llama-server.exe"
        cpu = base / "cpu" / "llama-server.exe"
        sys32 = Path(os.environ.get("SystemRoot") or os.environ.get("WINDIR") or "") / "System32"
        if vulkan.exists() and (sys32 / "vulkan-1.dll").exists():
            return vulkan
        if cpu.exists():
            return cpu
        if vulkan.exists():
            return vulkan
        return None

    def llm_ready(self, port: int, model_names: Optional[List[str]] = None) -> Optional[Dict[str, Any]]:
        data = http_json(f"http://127.0.0.1:{port}/v1/models", timeout=3.0)
        if not isinstance(data, dict) or not data.get("data"):
            return None
        ids = [str(item.get("id", "")) for item in data.get("data", []) if isinstance(item, dict)]
        if model_names:
            for want in model_names:
                for got in ids:
                    if got == want or want in got or got in want:
                        return {"port": port, "model": got, "ids": ids}
            return None
        return {"port": port, "model": ids[0] if ids else MODEL_ALIAS, "ids": ids}

    def start_llm(self, model_path: Path) -> Dict[str, Any]:
        # 1) 已有服务优先复用（设置 ZSEARCH_FORCE_BUNDLED=1 可强制验证内置引擎）
        force_bundled = os.environ.get("ZSEARCH_FORCE_BUNDLED", "").strip() == "1"
        if not force_bundled:
            for port in (LLM_PORT, LLM_PORT_FALLBACK):
                hit = self.llm_ready(port, [MODEL_ALIAS, "qwen3-4b-instruct-2507"])
                if hit:
                    self.log(f"复用本机推理服务 127.0.0.1:{port}（模型 {hit['model']}）")
                    return hit
        if self.check_only or self.download_only:
            return {"port": LLM_PORT, "model": MODEL_ALIAS, "ids": [MODEL_ALIAS], "running": False}
        if not model_path.exists():
            raise RuntimeError("未找到本地模型文件，无法启动推理服务")
        server = self.bundled_llama()
        if server is None:
            raise RuntimeError("未找到内置 llama.cpp 推理引擎（runtime/llama）")
        env_port = os.environ.get("ZSEARCH_LLM_PORT", "").strip()
        if env_port.isdigit():
            port = int(env_port)
        else:
            port = LLM_PORT if not port_open("127.0.0.1", LLM_PORT) else LLM_PORT_FALLBACK
        cmd = [
            str(server), "--model", str(model_path), "--host", "127.0.0.1", "--port", str(port),
            "--alias", MODEL_ALIAS, "-c", "8192", "--jinja",
        ]
        if "vulkan" in str(server).lower():
            cmd += ["-ngl", "99"]
        logf = self.logs / "llama-server.log"
        out = logf.open("a", encoding="utf-8")
        flags = 0x08000000 if os.name == "nt" else 0
        proc = subprocess.Popen(cmd, cwd=str(server.parent), stdout=out, stderr=subprocess.STDOUT,
                                creationflags=flags if os.name == "nt" else 0)
        self.log(f"正在启动内置本地推理服务（端口 {port}）…")
        deadline = time.time() + 240
        while time.time() < deadline:
            if proc.poll() is not None:
                tail = ""
                try:
                    tail = logf.read_text(encoding="utf-8", errors="replace")[-400:]
                except OSError:
                    pass
                raise RuntimeError(f"本地推理服务启动失败（退出码 {proc.returncode}）：{tail}")
            hit = self.llm_ready(port, [MODEL_ALIAS])
            if hit:
                self.log(f"本地推理服务已就绪：127.0.0.1:{port}")
                hit["running"] = True
                hit["pid"] = proc.pid
                return hit
            time.sleep(1.0)
        raise RuntimeError("本地推理服务启动超时（240 秒）")

    # ------------------------------------------------------------------ config
    def write_app_config(self, base_url: str, model: str) -> None:
        app_dir = self.root / "app"
        if not app_dir.exists():
            app_dir = self.root
        cfg_path = app_dir / "zsearch.config.json"
        cfg = load_json(cfg_path) or {}
        cfg.update({
            "provider": "local",
            "local_base_url": base_url,
            "local_model": model,
            "deepseek_base_url": cfg.get("deepseek_base_url", "https://api.deepseek.com/v1"),
            "deepseek_model": cfg.get("deepseek_model", "deepseek-chat"),
            "deepseek_api_key": cfg.get("deepseek_api_key", ""),
            "engines": cfg.get("engines") or DEFAULT_ENGINES,
            "timeout_sec": cfg.get("timeout_sec", 25),
            "fetch_timeout_sec": cfg.get("fetch_timeout_sec", 25),
            "max_per_engine": cfg.get("max_per_engine", 8),
            "fetch_top_n": cfg.get("fetch_top_n", 4),
            "max_variants": cfg.get("max_variants", 3),
            "theme": cfg.get("theme", "dark"),
        })
        filt = cfg.setdefault("filter", {})
        filt.setdefault("include_words", [])
        filt.setdefault("exclude_words", [])
        filt.setdefault("min_score", 0.0)
        filt.setdefault("use_ai_filter", True)
        filt.setdefault("use_feedback", True)
        save_json(cfg_path, cfg)
        self.log(f"已写入本地模型配置：{cfg_path}")

    # -------------------------------------------------------------------- main
    def run(self) -> int:
        emit(2, "检查安装目录与运行环境")
        self.state.mkdir(parents=True, exist_ok=True)
        emit(6, "部署内置 Z-AgentHub 运行环境")
        hub_dir = self.deploy_agenthub()
        emit(14, "启动 Z-AgentHub 本地运行时")
        self.start_agenthub(hub_dir)
        if self.download_only and self.check_only:
            emit(100, "检查完成")
            return 0
        emit(18, "检查本地大模型")
        model_path = self.ensure_model(confirmed=True)
        emit(82, "准备本地推理服务")
        llm = self.start_llm(model_path)
        base_url = f"http://127.0.0.1:{llm['port']}/v1"
        emit(94, "写入 ZSearch Studio 本地模型配置")
        self.write_app_config(base_url, str(llm.get("model") or MODEL_ALIAS))
        self.result.update({
            "model_path": str(model_path),
            "llm_base_url": base_url,
            "llm_model": str(llm.get("model") or MODEL_ALIAS),
            "llm_port": llm["port"],
            "llm_running": bool(llm.get("running", True)),
        })
        save_json(self.state / "state.json", self.result)
        mode = "CHECK" if self.check_only else "READY"
        emit(100, f"{mode} 本地搜索环境已就绪 · {base_url} · {self.result['llm_model']}")
        return 0


def default_root() -> Path:
    return Path(__file__).resolve().parents[1]


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="ZSearch Studio 本地运行环境引导器")
    parser.add_argument("--root", default="", help="安装根目录（默认自动探测）")
    parser.add_argument("--state-dir", default="", help="应用数据目录（默认 %%LOCALAPPDATA%%\\ZSearchStudio）")
    parser.add_argument("--check", action="store_true", help="只检查不下载不启动")
    parser.add_argument("--download-only", action="store_true", help="只部署与下载模型，不启动推理")
    parser.add_argument("--quiet", action="store_true", help="不输出 LOG 行")
    args = parser.parse_args(argv)
    root = Path(args.root) if args.root else default_root()
    state = Path(args.state_dir) if args.state_dir else Path(os.environ.get("LOCALAPPDATA", str(Path.home()))) / "ZSearchStudio"
    try:
        boot = Bootstrap(root, state, check_only=args.check, download_only=args.download_only, quiet=args.quiet)
        return boot.run()
    except Exception as exc:  # noqa: BLE001
        emit(100, f"ERROR {exc}")
        return 1


if __name__ == "__main__":
    sys.exit(main())