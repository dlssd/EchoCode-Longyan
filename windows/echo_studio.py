#!/usr/bin/env python3
"""EchoCode Voice Studio — Cross-platform (Windows 10/11 + Linux/macOS) Bailian TTS app & CLI.

Zero third-party dependencies (Python 3.10+ standard library only).
- On Windows, encrypts Bailian credentials via native Windows DPAPI (crypt32.dll).
- Launches as a standalone desktop window via Edge/Chrome --app mode (or default browser).
- Also works directly as a CLI (`synth`, `voices`, `test`) for AI assistant integration.
"""

from __future__ import annotations

import base64
import ctypes
import ctypes.wintypes as wintypes
import datetime
import http.server
import io
import json
import os
import pathlib
import re
import secrets
import shutil
import socketserver
import struct
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
import webbrowser
from typing import Any

APP_VERSION = "1.1.0"
DEFAULT_MODEL = "qwen-audio-3.1-tts-flash"
SUPPORTED_MODELS = ["qwen-audio-3.1-tts-flash", "qwen-audio-3.1-tts-plus"]


def resource_path(filename: str) -> pathlib.Path:
    base = pathlib.Path(getattr(sys, "_MEIPASS", pathlib.Path(__file__).resolve().parent))
    return base / filename


def app_data_dir() -> pathlib.Path:
    if sys.platform == "win32":
        root = os.environ.get("LOCALAPPDATA") or str(pathlib.Path.home() / "AppData" / "Local")
        d = pathlib.Path(root) / "EchoCode"
    elif sys.platform == "darwin":
        d = pathlib.Path.home() / "Library" / "Application Support" / "EchoCode"
    else:
        d = pathlib.Path.home() / ".config" / "echocode"
    d.mkdir(parents=True, exist_ok=True)
    return d


def default_output_root() -> pathlib.Path:
    return pathlib.Path.home() / "Documents" / "EchoCode配音"


# MARK: - Secure Credential Storage (Windows DPAPI / 0600 fallback)


class _DATA_BLOB(ctypes.Structure):
    _fields_ = [("cbData", wintypes.DWORD), ("pbData", ctypes.POINTER(ctypes.c_char))]


def _dpapi_protect(raw: bytes) -> bytes:
    crypt32 = ctypes.windll.crypt32
    kernel32 = ctypes.windll.kernel32
    buf = ctypes.create_string_buffer(raw, len(raw))
    blob_in = _DATA_BLOB(len(raw), buf)
    blob_out = _DATA_BLOB()
    if not crypt32.CryptProtectData(
        ctypes.byref(blob_in), "EchoCode Bailian", None, None, None, 0, ctypes.byref(blob_out)
    ):
        raise RuntimeError("Windows DPAPI 加密失败")
    try:
        return ctypes.string_at(blob_out.pbData, blob_out.cbData)
    finally:
        kernel32.LocalFree(blob_out.pbData)


def _dpapi_unprotect(enc: bytes) -> bytes:
    crypt32 = ctypes.windll.crypt32
    kernel32 = ctypes.windll.kernel32
    buf = ctypes.create_string_buffer(enc, len(enc))
    blob_in = _DATA_BLOB(len(enc), buf)
    blob_out = _DATA_BLOB()
    if not crypt32.CryptUnprotectData(
        ctypes.byref(blob_in), None, None, None, None, 0, ctypes.byref(blob_out)
    ):
        raise RuntimeError("Windows DPAPI 解密失败")
    try:
        return ctypes.string_at(blob_out.pbData, blob_out.cbData)
    finally:
        kernel32.LocalFree(blob_out.pbData)


def valid_workspace(ws: str) -> bool:
    return bool(re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9-]{0,61}[a-zA-Z0-9]", ws.strip()))


def save_credentials(workspace: str, api_key: str) -> None:
    ws = workspace.strip()
    key = api_key.strip()
    if not valid_workspace(ws):
        raise ValueError("北京业务空间 ID 格式不正确（仅支持字母、数字和短横线，不含域名）")
    if not key.startswith("sk-") or len(key) <= 20:
        raise ValueError("百炼 API Key 应以 sk- 开头且长度大于 20 位")
    payload = json.dumps({"workspace": ws, "api_key": key}).encode("utf-8")
    if sys.platform == "win32":
        cred_file = app_data_dir() / "credentials.dpapi"
        cred_file.write_bytes(_dpapi_protect(payload))
    else:
        cred_file = app_data_dir() / "credentials.json"
        cred_file.write_bytes(payload)
        try:
            os.chmod(cred_file, 0o600)
        except OSError:
            pass


def load_credentials() -> tuple[str, str]:
    env_ws = os.environ.get("ECHOCODE_WORKSPACE", "").strip()
    env_key = os.environ.get("DASHSCOPE_API_KEY", "").strip()
    if sys.platform == "win32":
        cred_file = app_data_dir() / "credentials.dpapi"
        if cred_file.exists():
            data = json.loads(_dpapi_unprotect(cred_file.read_bytes()).decode("utf-8"))
            return data["workspace"].strip(), data["api_key"].strip()
    else:
        cred_file = app_data_dir() / "credentials.json"
        if cred_file.exists():
            data = json.loads(cred_file.read_text(encoding="utf-8"))
            return data["workspace"].strip(), data["api_key"].strip()
    if env_ws and env_key:
        return env_ws, env_key
    raise PermissionError("尚未配置百炼密钥，请先前往「API 与设置」保存北京业务空间 ID 与 API Key")


def load_prefs() -> dict[str, Any]:
    p = app_data_dir() / "studio-prefs.json"
    if p.exists():
        try:
            return json.loads(p.read_text(encoding="utf-8"))
        except Exception:
            pass
    return {
        "model": DEFAULT_MODEL,
        "output_root": str(default_output_root()),
        "favorites": ["longyan_v3.1", "yuxiaoyun_v3.1", "anmingyuan_v3.1", "longshu_v3.1"],
        "custom_voices": [],
    }


def save_prefs(prefs: dict[str, Any]) -> None:
    p = app_data_dir() / "studio-prefs.json"
    p.write_text(json.dumps(prefs, ensure_ascii=False, indent=2), encoding="utf-8")


# MARK: - Voice Catalog & Text Helpers


def load_builtin_voices() -> list[dict[str, Any]]:
    path = resource_path("voices_data.json")
    return json.loads(path.read_text(encoding="utf-8"))


def weighted_length(text: str) -> int:
    total = 0
    for ch in text:
        v = ord(ch)
        is_cjk = (
            (0x4E00 <= v <= 0x9FFF)
            or (0x3400 <= v <= 0x4DBF)
            or (0xF900 <= v <= 0xFAFF)
            or (0x20000 <= v <= 0x2A6DF)
        )
        total += 2 if is_cjk else 1
    return total


def clamp_instruction(text: str, max_weighted: int = 100) -> str:
    trimmed = text.strip()
    if not trimmed:
        return ""
    total = 0
    out: list[str] = []
    for ch in trimmed:
        cost = weighted_length(ch)
        if total + cost > max_weighted:
            break
        out.append(ch)
        total += cost
    return "".join(out)


def split_long_text_if_needed(text: str, limit: int = 950) -> list[str]:
    cleaned = text.strip()
    if not cleaned:
        return []
    if len(cleaned) <= limit:
        return [cleaned]
    chunks: list[str] = []
    rest = cleaned
    while rest:
        if len(rest) <= limit:
            chunks.append(rest)
            break
        window = rest[:limit]
        cut = -1
        para = window.rfind("\n\n")
        if para > limit // 3:
            cut = para + 2
        if cut < 0:
            for i in range(len(window) - 1, limit // 3, -1):
                if window[i] in "。！？!?\n":
                    cut = i + 1
                    break
        if cut < 0:
            for i in range(len(window) - 1, limit // 2, -1):
                if window[i] in "，；,;、":
                    cut = i + 1
                    break
        if cut < 0:
            cut = limit
        part = rest[:cut].strip()
        if part:
            chunks.append(part)
        rest = rest[cut:].strip()
    return chunks


# MARK: - Bailian Error Diagnostics


class BailianError(Exception):
    def __init__(self, status: int, code: str, server_msg: str, summary: str, suggestion: str):
        super().__init__(f"{summary}（{suggestion}）" if suggestion else summary)
        self.status = status
        self.code = code
        self.server_msg = server_msg
        self.summary = summary
        self.suggestion = suggestion

    @classmethod
    def classify(cls, status: int, code: str, message: str) -> "BailianError":
        lower = f"{code} {message}".lower()
        if status == 401 or "invalidapikey" in lower or "unauthorized" in lower:
            return cls(
                status, code, message,
                f"百炼 API Key 无效或已过期（HTTP {status}）",
                "点击「API Key 管理」核对密钥是否失效或被删除，重新粘贴保存即可",
            )
        if any(k in lower for k in ("allocationquota", "free", "arrearage", "exhausted", "quota")):
            tag = code or f"HTTP {status}"
            return cls(
                status, code, message,
                f"免费额度已用完或触发用完即停（{tag}）",
                "点击「免费额度」或「模型用量」查看对应模型的剩余额度",
            )
        if status == 403 or "accessdenied" in lower or "forbidden" in lower:
            return cls(
                status, code, message,
                f"当前密钥无权访问该模型或业务空间（HTTP {status}）",
                "检查密钥是否授权了所选模型，以及北京业务空间 ID 是否一致",
            )
        if status == 429 or "throttl" in lower or "rate" in lower:
            return cls(status, code, message, "请求太频繁触发百炼限流（HTTP 429）", "稍等 2 秒再重试")
        if status == 400 or "invalidparameter" in lower or "411" in lower:
            tag = code or "HTTP 400"
            return cls(
                status, code, message,
                f"参数或音色与模型不匹配（{tag}）",
                message or "请确认所选音色支持当前模型",
            )
        if status == 404:
            return cls(
                status, code, message,
                "接口地址或北京业务空间 ID 不存在（HTTP 404）",
                "检查「北京业务空间 ID」是否填对（只填空间 ID，不含域名）",
            )
        detail = ": ".join(x for x in (code, message) if x)
        suffix = f" · {detail}" if detail else ""
        return cls(
            status, code, message,
            f"百炼合成失败（HTTP {status}{suffix}）",
            "可点击「测试连接」或前往百炼控制台查看账号状态",
        )


# MARK: - WAV / Audio Helpers


def parse_wav_header(data: bytes) -> dict[str, int] | None:
    if len(data) < 44 or not data.startswith(b"RIFF"):
        return None
    idx = data.find(b"data", 12, min(512, len(data)))
    if idx < 0 or idx + 8 > len(data):
        return None
    channels = max(1, struct.unpack_from("<H", data, 22)[0])
    sample_rate = max(8000, struct.unpack_from("<I", data, 24)[0])
    byte_rate = struct.unpack_from("<I", data, 28)[0]
    bits_per_sample = max(8, struct.unpack_from("<H", data, 34)[0])
    byte_rate = max(sample_rate * channels * (bits_per_sample // 8), byte_rate)
    return {
        "channels": channels,
        "sample_rate": sample_rate,
        "bits_per_sample": bits_per_sample,
        "byte_rate": byte_rate,
        "data_offset": idx + 8,
    }


def fix_wav_header(data: bytes) -> bytes:
    if len(data) < 44 or not data.startswith(b"RIFF"):
        return data
    idx = data.find(b"data", 12, min(512, len(data)))
    if idx < 0 or idx + 8 > len(data):
        return data
    arr = bytearray(data)
    struct.pack_into("<I", arr, 4, max(0, len(arr) - 8))
    struct.pack_into("<I", arr, idx + 4, max(0, len(arr) - (idx + 8)))
    return bytes(arr)


def measure_wav_duration_ms(data: bytes, fallback_sr: int = 24000) -> int:
    h = parse_wav_header(data)
    if not h or h["byte_rate"] <= 0:
        return 0
    pcm_len = max(0, len(data) - h["data_offset"])
    return round(pcm_len / h["byte_rate"] * 1000)


def concatenate_wav(clips: list[bytes], gap_ms: int = 0) -> bytes:
    if not clips:
        raise ValueError("没有可拼接的 WAV 片段")
    first = clips[0]
    h0 = parse_wav_header(first)
    if not h0:
        raise ValueError("WAV 文件头损坏")
    out = bytearray(first[: h0["data_offset"]])
    frame_size = max(2, h0["channels"] * (h0["bits_per_sample"] // 8))
    silence_frames = round(max(0, gap_ms) / 1000.0 * h0["sample_rate"])
    silence = bytes(silence_frames * frame_size)
    for i, clip in enumerate(clips):
        h = parse_wav_header(clip)
        if not h or len(clip) <= h["data_offset"]:
            continue
        out.extend(clip[h["data_offset"] :])
        if i < len(clips) - 1 and silence:
            out.extend(silence)
    return fix_wav_header(bytes(out))


def strip_id3_tag(data: bytes) -> bytes:
    if len(data) > 10 and data[:3] == b"ID3":
        size = (
            ((data[6] & 0x7F) << 21)
            | ((data[7] & 0x7F) << 14)
            | ((data[8] & 0x7F) << 7)
            | (data[9] & 0x7F)
        )
        offset = 10 + size
        if offset < len(data):
            return data[offset:]
    return data


def is_allowed_audio_url(url: str) -> bool:
    parsed = urllib.parse.urlparse(url)
    host = (parsed.hostname or "").lower()
    return parsed.scheme == "https" and (
        host.endswith(".aliyuncs.com") or host.endswith(".aliyuncs.com.cn")
    )


# MARK: - Bailian SSE Synthesis + Timestamps


class _NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def build_bailian_payload(
    text: str,
    model: str,
    voice_id: str,
    fmt: str = "wav",
    sample_rate: int = 24000,
    rate: float = 1.0,
    pitch: float = 1.0,
    volume: int = 50,
    instruction: str = "",
    word_timestamp_enabled: bool = True,
) -> dict[str, Any]:
    r = round(min(2.0, max(0.5, float(rate))), 2)
    p = round(min(2.0, max(0.5, float(pitch))), 2)
    v = int(min(100, max(0, int(volume))))
    inp: dict[str, Any] = {
        "text": text,
        "voice": voice_id,
        "format": fmt,
        "sample_rate": sample_rate,
    }
    if abs(r - 1.0) > 0.001:
        inp["rate"] = r
    if abs(p - 1.0) > 0.001:
        inp["pitch"] = p
    if v != 50:
        inp["volume"] = v
    if word_timestamp_enabled:
        inp["word_timestamp_enabled"] = True
    instr = clamp_instruction(instruction)
    if instr:
        inp["instruction"] = instr
    return {"model": model or DEFAULT_MODEL, "input": inp}


def parse_sse_response(
    raw_sse: bytes,
    original_text: str,
    fmt: str,
    sample_rate: int,
) -> dict[str, Any]:
    stream_audio = bytearray()
    wav_data_offset = 44
    sentences_by_idx: dict[int, dict[str, Any]] = {}
    sentence_order: list[int] = []
    active_idx: int | None = None
    input_tokens = output_tokens = total_tokens = characters = 0
    request_id = ""
    final_audio_url = ""
    saw_data = False

    def cur_pcm_bytes() -> int:
        return max(0, len(stream_audio) - wav_data_offset) if fmt == "wav" else len(stream_audio)

    for raw_line in raw_sse.decode("utf-8", errors="replace").splitlines():
        line = raw_line.strip()
        if not line.startswith("data:"):
            continue
        saw_data = True
        payload = line[5:].strip()
        try:
            event = json.loads(payload)
        except Exception:
            continue
        if isinstance(event, dict) and event.get("code"):
            raise BailianError.classify(200, str(event.get("code", "")), str(event.get("message", "")))
        if event.get("request_id"):
            request_id = str(event["request_id"])
        usage = event.get("usage") or {}
        if isinstance(usage, dict):
            input_tokens = max(input_tokens, int(usage.get("input_tokens") or 0))
            output_tokens = max(output_tokens, int(usage.get("output_tokens") or 0))
            tot = int(usage.get("total_tokens") or (input_tokens + output_tokens))
            total_tokens = max(total_tokens, tot)
            characters = max(characters, int(usage.get("characters") or 0))

        out = event.get("output") or {}
        if not isinstance(out, dict):
            continue
        event_type = str(out.get("type") or "")
        orig = str(out.get("original_text") or "").strip() or str(out.get("normalized_text") or "").strip()

        sent = out.get("sentence") or {}
        sent_idx = sent.get("index") if isinstance(sent, dict) else None
        parsed_words: list[dict[str, Any]] = []
        if isinstance(sent, dict) and isinstance(sent.get("words"), list):
            for w in sent["words"]:
                if not isinstance(w, dict):
                    continue
                wt = str(w.get("text") or "")
                b = int(w.get("begin_time") or 0)
                e = max(b, int(w.get("end_time") or b))
                if wt or e > b:
                    parsed_words.append({"text": wt, "begin_ms": b, "end_ms": e})

        if sent_idx is not None:
            sent_idx = int(sent_idx)
            if sent_idx not in sentences_by_idx:
                sentence_order.append(sent_idx)
                sentences_by_idx[sent_idx] = {
                    "index": sent_idx,
                    "text": orig,
                    "words": [],
                    "pcm_start": cur_pcm_bytes(),
                    "pcm_end": cur_pcm_bytes(),
                }
            if orig:
                sentences_by_idx[sent_idx]["text"] = orig
            if parsed_words:
                existing = sentences_by_idx[sent_idx]["words"]
                if len(parsed_words) >= len(existing) and (
                    not existing or parsed_words[0]["begin_ms"] == existing[0]["begin_ms"]
                ):
                    sentences_by_idx[sent_idx]["words"] = parsed_words
                else:
                    for w in parsed_words:
                        if w not in existing:
                            existing.append(w)
            active_idx = sent_idx

        clip = out.get("audio") or {}
        if isinstance(clip, dict):
            if clip.get("url") and is_allowed_audio_url(str(clip["url"])):
                final_audio_url = str(clip["url"])
            encoded = clip.get("data")
            if isinstance(encoded, str) and encoded:
                chunk = base64.b64decode(encoded)
                if fmt == "wav":
                    if not stream_audio:
                        stream_audio.extend(chunk)
                        h = parse_wav_header(bytes(stream_audio))
                        if h:
                            wav_data_offset = h["data_offset"]
                    elif len(chunk) > 44 and chunk.startswith(b"RIFF"):
                        h = parse_wav_header(chunk)
                        stream_audio.extend(chunk[h["data_offset"] :] if h else chunk)
                    else:
                        stream_audio.extend(chunk)
                else:
                    stream_audio.extend(chunk)
                target_idx = sent_idx if sent_idx is not None else active_idx
                if target_idx is not None and target_idx in sentences_by_idx:
                    sentences_by_idx[target_idx]["pcm_end"] = cur_pcm_bytes()

        if event_type == "sentence-end" and sent_idx is not None and sent_idx in sentences_by_idx:
            sentences_by_idx[sent_idx]["pcm_end"] = cur_pcm_bytes()

    if not saw_data:
        try:
            obj = json.loads(raw_sse.decode("utf-8", errors="replace"))
            if isinstance(obj, dict) and obj.get("code"):
                raise BailianError.classify(200, str(obj["code"]), str(obj.get("message", "")))
        except BailianError:
            raise
        except Exception:
            pass
        raise BailianError(200, "EmptyStream", "", "百炼返回了空音频数据", "请检查文案或重试一次")

    audio_bytes = fix_wav_header(bytes(stream_audio)) if fmt == "wav" else bytes(stream_audio)
    bytes_per_sec = float(sample_rate * 2)
    if fmt == "wav":
        h = parse_wav_header(audio_bytes)
        if h and h["byte_rate"] > 0:
            bytes_per_sec = float(h["byte_rate"])

    final_sentences: list[dict[str, Any]] = []
    prev_end_ms = 0
    for pos, idx in enumerate(sentence_order):
        d = sentences_by_idx[idx]
        text = d["text"].strip() or "".join(w["text"] for w in d["words"]).strip()
        if not text and not d["words"] and d["pcm_end"] <= d["pcm_start"]:
            continue
        byte_start_ms = round(d["pcm_start"] / bytes_per_sec * 1000) if fmt == "wav" else prev_end_ms
        byte_end_ms = round(d["pcm_end"] / bytes_per_sec * 1000) if fmt == "wav" else prev_end_ms

        if d["words"]:
            raw_start = d["words"][0]["begin_ms"]
            if pos > 0 and raw_start < prev_end_ms - 80:
                shift = max(prev_end_ms, byte_start_ms) if fmt == "wav" else prev_end_ms
            else:
                shift = 0
            words = [
                {
                    "text": w["text"],
                    "begin_ms": w["begin_ms"] + shift,
                    "end_ms": max(w["begin_ms"] + shift, w["end_ms"] + shift),
                }
                for w in d["words"]
            ]
            s_begin = words[0]["begin_ms"]
            s_end = max(s_begin, words[-1]["end_ms"])
            final_sentences.append(
                {
                    "index": len(final_sentences),
                    "text": text,
                    "begin_ms": s_begin,
                    "end_ms": s_end,
                    "duration_ms": max(0, s_end - s_begin),
                    "words": words,
                }
            )
            prev_end_ms = max(prev_end_ms, s_end)
        elif fmt == "wav" and byte_end_ms > byte_start_ms:
            final_sentences.append(
                {
                    "index": len(final_sentences),
                    "text": text,
                    "begin_ms": byte_start_ms,
                    "end_ms": byte_end_ms,
                    "duration_ms": byte_end_ms - byte_start_ms,
                    "words": [],
                }
            )
            prev_end_ms = max(prev_end_ms, byte_end_ms)
        else:
            final_sentences.append(
                {
                    "index": len(final_sentences),
                    "text": text,
                    "begin_ms": prev_end_ms,
                    "end_ms": prev_end_ms,
                    "duration_ms": 0,
                    "words": [],
                }
            )

    duration_ms = (
        measure_wav_duration_ms(audio_bytes, sample_rate)
        if fmt == "wav"
        else max(prev_end_ms, round(len(audio_bytes) / 16.0))
    )

    if final_sentences and all(s["duration_ms"] == 0 for s in final_sentences) and duration_ms > 0:
        total_chars = max(1, sum(max(1, len(s["text"])) for s in final_sentences))
        cursor = 0
        for i, s in enumerate(final_sentences):
            dur = (
                max(0, duration_ms - cursor)
                if i == len(final_sentences) - 1
                else round(duration_ms * max(1, len(s["text"])) / total_chars)
            )
            s["begin_ms"] = cursor
            s["end_ms"] = cursor + dur
            s["duration_ms"] = dur
            cursor += dur

    if not final_sentences:
        final_sentences = [
            {
                "index": 0,
                "text": original_text.strip(),
                "begin_ms": 0,
                "end_ms": duration_ms,
                "duration_ms": duration_ms,
                "words": [],
            }
        ]

    return {
        "audio_bytes": audio_bytes,
        "final_audio_url": final_audio_url,
        "format": fmt,
        "sample_rate": sample_rate,
        "duration_ms": duration_ms,
        "sentences": final_sentences,
        "input_tokens": input_tokens,
        "output_tokens": output_tokens,
        "total_tokens": total_tokens,
        "characters": max(characters, len(original_text)),
        "request_id": request_id,
    }


def synthesize_single(
    text: str,
    workspace: str,
    api_key: str,
    model: str = DEFAULT_MODEL,
    voice_id: str = "longyan_v3.1",
    fmt: str = "wav",
    sample_rate: int = 24000,
    rate: float = 1.0,
    pitch: float = 1.0,
    instruction: str = "",
    word_timestamp_enabled: bool = True,
) -> dict[str, Any]:
    if not valid_workspace(workspace):
        raise ValueError("北京业务空间 ID 格式不正确")
    url = f"https://{workspace.strip()}.cn-beijing.maas.aliyuncs.com/api/v1/services/audio/tts/SpeechSynthesizer"
    body = json.dumps(
        build_bailian_payload(
            text=text, model=model, voice_id=voice_id, fmt=fmt, sample_rate=sample_rate,
            rate=rate, pitch=pitch, instruction=instruction,
            word_timestamp_enabled=word_timestamp_enabled,
        )
    ).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=body,
        headers={
            "Content-Type": "application/json",
            "Authorization": f"Bearer {api_key.strip()}",
            "X-DashScope-SSE": "enable",
        },
        method="POST",
    )
    opener = urllib.request.build_opener(_NoRedirect())
    try:
        with opener.open(req, timeout=120) as resp:
            raw = resp.read()
    except urllib.error.HTTPError as e:
        err_body = e.read()
        code = ""
        msg = ""
        try:
            obj = json.loads(err_body.decode("utf-8", errors="replace"))
            code = str(obj.get("code") or "")
            msg = str(obj.get("message") or "")
        except Exception:
            msg = err_body[:240].decode("utf-8", errors="replace").strip()
        raise BailianError.classify(e.code, code, msg) from e
    except Exception as e:
        raise BailianError(
            0, "NetworkError", str(e),
            f"无法连接阿里云百炼服务（{e}）",
            "请检查网络连接、代理设置或业务空间 ID 是否正确",
        ) from e

    res = parse_sse_response(raw, text, fmt, sample_rate)
    if fmt == "mp3" and res["final_audio_url"] and is_allowed_audio_url(res["final_audio_url"]):
        try:
            with opener.open(res["final_audio_url"], timeout=60) as dl:
                downloaded = dl.read()
                if len(downloaded) > 128:
                    res["audio_bytes"] = downloaded
        except Exception:
            pass
    if (fmt == "wav" and len(res["audio_bytes"]) <= 44) or (fmt == "mp3" and len(res["audio_bytes"]) <= 128):
        raise BailianError(200, "EmptyAudio", "", "未收到有效音频数据", "请检查文案后重试")
    res.update({"model": model, "voice_id": voice_id, "rate": rate, "pitch": pitch, "instruction": instruction})
    return res


def synthesize_text(
    text: str,
    model: str = DEFAULT_MODEL,
    voice_id: str = "longyan_v3.1",
    fmt: str = "wav",
    rate: float = 1.0,
    pitch: float = 1.0,
    instruction: str = "",
    word_timestamp_enabled: bool = True,
) -> dict[str, Any]:
    ws, key = load_credentials()
    parts = split_long_text_if_needed(text, limit=950)
    if not parts:
        raise ValueError("配音文案不能为空")
    if len(parts) == 1:
        return synthesize_single(
            parts[0], ws, key, model=model, voice_id=voice_id, fmt=fmt,
            rate=rate, pitch=pitch, instruction=instruction,
            word_timestamp_enabled=word_timestamp_enabled,
        )
    results = [
        synthesize_single(
            p, ws, key, model=model, voice_id=voice_id, fmt=fmt,
            rate=rate, pitch=pitch, instruction=instruction,
            word_timestamp_enabled=word_timestamp_enabled,
        )
        for p in parts
    ]
    return merge_results(results, gap_ms=0, fmt=fmt)


def merge_results(results: list[dict[str, Any]], gap_ms: int, fmt: str) -> dict[str, Any]:
    if len(results) == 1:
        return results[0]
    all_sentences: list[dict[str, Any]] = []
    cursor = 0
    if fmt == "wav":
        audio = concatenate_wav([r["audio_bytes"] for r in results], gap_ms=gap_ms)
        for i, r in enumerate(results):
            for s in r["sentences"]:
                all_sentences.append(
                    {
                        "index": len(all_sentences),
                        "text": s["text"],
                        "begin_ms": s["begin_ms"] + cursor,
                        "end_ms": s["end_ms"] + cursor,
                        "duration_ms": s["duration_ms"],
                        "words": [
                            {"text": w["text"], "begin_ms": w["begin_ms"] + cursor, "end_ms": w["end_ms"] + cursor}
                            for w in s.get("words", [])
                        ],
                    }
                )
            cursor += r["duration_ms"] + (max(0, gap_ms) if i < len(results) - 1 else 0)
        total_ms = max(cursor, measure_wav_duration_ms(audio))
    else:
        combined = bytearray()
        for r in results:
            combined.extend(strip_id3_tag(r["audio_bytes"]))
            for s in r["sentences"]:
                all_sentences.append(
                    {
                        "index": len(all_sentences),
                        "text": s["text"],
                        "begin_ms": s["begin_ms"] + cursor,
                        "end_ms": s["end_ms"] + cursor,
                        "duration_ms": s["duration_ms"],
                        "words": [
                            {"text": w["text"], "begin_ms": w["begin_ms"] + cursor, "end_ms": w["end_ms"] + cursor}
                            for w in s.get("words", [])
                        ],
                    }
                )
            cursor += r["duration_ms"]
        audio = bytes(combined)
        total_ms = cursor
    last = results[-1]
    return {
        "audio_bytes": audio,
        "format": fmt,
        "sample_rate": last["sample_rate"],
        "duration_ms": total_ms,
        "sentences": all_sentences,
        "input_tokens": sum(r["input_tokens"] for r in results),
        "output_tokens": sum(r["output_tokens"] for r in results),
        "total_tokens": sum(r["total_tokens"] for r in results),
        "characters": sum(r["characters"] for r in results),
        "request_id": last.get("request_id", ""),
        "model": last.get("model", DEFAULT_MODEL),
        "voice_id": last.get("voice_id", "longyan_v3.1"),
        "rate": last.get("rate", 1.0),
        "pitch": last.get("pitch", 1.0),
        "instruction": last.get("instruction", ""),
    }


# MARK: - Timeline Formatting & Export


def format_clock(ms: int) -> str:
    ms = max(0, int(ms))
    return f"{ms // 60000:02d}:{(ms % 60000) // 1000:02d}.{(ms % 1000) // 10:02d}"


def format_srt_time(ms: int) -> str:
    ms = max(0, int(ms))
    h = ms // 3_600_000
    m = (ms % 3_600_000) // 60_000
    s = (ms % 60_000) // 1000
    rem = ms % 1000
    return f"{h:02d}:{m:02d}:{s:02d},{rem:03d}"


def safe_filename(raw: str, fallback: str = "配音") -> str:
    s = re.sub(r'[/:\\?%*|\"<>]', "-", raw.strip())
    s = re.sub(r"\s+", "-", s).strip("-.")
    return s[:36] if s else fallback


def build_srt(sentences: list[dict[str, Any]]) -> str:
    lines: list[str] = []
    idx = 0
    for s in sentences:
        text = s["text"].strip()
        if not text:
            continue
        idx += 1
        lines.append(str(idx))
        lines.append(f"{format_srt_time(s['begin_ms'])} --> {format_srt_time(max(s['begin_ms'] + 100, s['end_ms']))}")
        lines.append(text)
        lines.append("")
    return "\n".join(lines)


def build_timestamps_txt(
    project_name: str,
    master_audio_path: str | None,
    fmt: str,
    sample_rate: int,
    total_ms: int,
    segments: list[dict[str, Any]],
    sentences: list[dict[str, Any]],
) -> str:
    lines = [
        "# EchoCode 配音时间轴",
        f"# 项目: {project_name}",
    ]
    if master_audio_path:
        lines.append(f"# 主音频: {master_audio_path}")
    voices = "、".join(sorted({f"{s['voice_name']}({s['voice_id']})" for s in segments}))
    lines.append(
        f"# 总时长: {format_clock(total_ms)} ({total_ms / 1000:.2f}s) | 格式: {fmt.upper()} {sample_rate}Hz | 音色: {voices}"
    )
    lines.append("")
    if len(segments) > 1 or any(s.get("target_seconds") or s.get("note") for s in segments):
        lines.append("## 分段信息（供音画对齐与节奏微调）")
        for i, seg in enumerate(segments):
            note_p = f" | 镜头: {seg['note']}" if seg.get("note") else ""
            target_p = ""
            if seg.get("target_seconds"):
                t = float(seg["target_seconds"])
                diff = seg["duration_ms"] / 1000.0 - t
                st = "刚好对齐" if abs(diff) <= 0.35 else (f"超长 +{diff:.2f}s" if diff > 0 else f"偏短 {diff:.2f}s")
                target_p = f" | 目标: {t:.2f}s（{st}）"
            file_p = f" | 文件: {seg['audio_path']}" if seg.get("audio_path") else ""
            lines.append(
                f"段落 {i + 1:02d} [{format_clock(seg['start_ms'])} -> {format_clock(seg['end_ms'])}] "
                f"({seg['duration_ms'] / 1000:.2f}s) | {seg['voice_name']} | 语速 {seg['rate']:g}×{note_p}{target_p}{file_p}"
            )
        lines.append("")
    lines.append("## 逐句时间轴")
    for s in sentences:
        lines.append(
            f"[{format_clock(s['begin_ms'])} -> {format_clock(s['end_ms'])}] ({s['duration_ms'] / 1000:.2f}s) {s['text']}"
        )
    return "\n".join(lines) + "\n"


def export_bundle(
    segments: list[dict[str, Any]],
    output_root: pathlib.Path,
    project_name: str,
    fmt: str = "wav",
    mode: str = "merged",
    gap_seconds: float = 0.25,
    write_txt: bool = True,
    write_srt: bool = True,
    write_json: bool = True,
) -> dict[str, Any]:
    output_root.mkdir(parents=True, exist_ok=True)
    stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    clean = safe_filename(project_name, "配音")
    folder = output_root / f"{stamp}-{clean}"
    folder.mkdir(parents=True, exist_ok=True)

    gap_ms = round(max(0.0, gap_seconds) * 1000) if fmt == "wav" else 0
    need_segments = mode in ("per_segment", "both")
    need_master = mode in ("merged", "both") or len(segments) == 1

    cursor = 0
    all_sentences: list[dict[str, Any]] = []
    seg_meta: list[dict[str, Any]] = []

    for i, seg in enumerate(segments):
        res = seg["result"]
        start_ms = cursor
        end_ms = cursor + res["duration_ms"]
        seg_path = None
        if need_segments:
            label = safe_filename(seg.get("note") or seg["voice_name"], seg["voice_name"])
            fp = folder / f"{i + 1:02d}_{label}.{fmt}"
            fp.write_bytes(res["audio_bytes"])
            seg_path = str(fp)
        meta: dict[str, Any] = {
            "index": i + 1,
            "note": seg.get("note", ""),
            "text": seg["text"],
            "voice_id": seg["voice_id"],
            "voice_name": seg["voice_name"],
            "model": res["model"],
            "rate": res["rate"],
            "pitch": res["pitch"],
            "instruction": res["instruction"],
            "start_ms": start_ms,
            "end_ms": end_ms,
            "duration_ms": res["duration_ms"],
            "start_clock": format_clock(start_ms),
            "end_clock": format_clock(end_ms),
        }
        if seg_path:
            meta["audio_path"] = seg_path
        if seg.get("target_seconds"):
            t_ms = round(float(seg["target_seconds"]) * 1000)
            meta["target_seconds"] = float(seg["target_seconds"])
            meta["target_duration_ms"] = t_ms
            meta["delta_ms"] = res["duration_ms"] - t_ms
        seg_meta.append(meta)

        for s in res["sentences"]:
            all_sentences.append(
                {
                    "index": len(all_sentences) + 1,
                    "text": s["text"],
                    "begin_ms": s["begin_ms"] + start_ms,
                    "end_ms": s["end_ms"] + start_ms,
                    "duration_ms": s["duration_ms"],
                    "begin_clock": format_clock(s["begin_ms"] + start_ms),
                    "end_clock": format_clock(s["end_ms"] + start_ms),
                    "words": [
                        {"text": w["text"], "begin_ms": w["begin_ms"] + start_ms, "end_ms": w["end_ms"] + start_ms}
                        for w in s.get("words", [])
                    ],
                }
            )
        cursor = end_ms + (gap_ms if i < len(segments) - 1 else 0)

    master_path = None
    total_ms = cursor
    if need_master:
        if len(segments) == 1:
            master_bytes = segments[0]["result"]["audio_bytes"]
        elif fmt == "wav":
            master_bytes = concatenate_wav([s["result"]["audio_bytes"] for s in segments], gap_ms=gap_ms)
        else:
            master_bytes = b"".join(strip_id3_tag(s["result"]["audio_bytes"]) for s in segments)
        mp = folder / f"{clean}.{fmt}"
        mp.write_bytes(master_bytes)
        master_path = str(mp)
        if fmt == "wav":
            total_ms = max(cursor, measure_wav_duration_ms(master_bytes))

    sr = segments[0]["result"]["sample_rate"]
    txt = build_timestamps_txt(project_name, master_path, fmt, sr, total_ms, seg_meta, all_sentences)
    srt = build_srt(all_sentences)
    timeline_obj: dict[str, Any] = {
        "tool": "EchoCode Voice Studio",
        "project": project_name,
        "folder_path": str(folder),
        "format": fmt,
        "sample_rate": sr,
        "segment_gap_ms": gap_ms,
        "total_duration_ms": total_ms,
        "total_duration_seconds": round(total_ms / 1000.0, 3),
        "total_duration_clock": format_clock(total_ms),
        "segments": seg_meta,
        "sentences": all_sentences,
    }
    if master_path:
        timeline_obj["audio_path"] = master_path
    json_str = json.dumps(timeline_obj, ensure_ascii=False, indent=2) + "\n"

    txt_path = srt_path = json_path = None
    if write_txt:
        p = folder / "timestamps.txt"
        p.write_text(txt, encoding="utf-8")
        txt_path = str(p)
    if write_srt:
        p = folder / "subtitles.srt"
        p.write_text(srt, encoding="utf-8")
        srt_path = str(p)
    if write_json:
        p = folder / "timeline.json"
        p.write_text(json_str, encoding="utf-8")
        json_path = str(p)
    (folder / "script.txt").write_text("\n\n".join(s["text"] for s in segments), encoding="utf-8")

    return {
        "ok": True,
        "folder": str(folder),
        "audio_path": master_path,
        "timestamps_txt": txt_path,
        "subtitles_srt": srt_path,
        "timeline_json": json_path,
        "total_duration_ms": total_ms,
        "total_duration_clock": format_clock(total_ms),
        "sentences": all_sentences,
        "timestamps_text": txt,
        "srt_text": srt,
        "json_text": json_str,
    }


def open_folder_native(path: pathlib.Path) -> None:
    path.mkdir(parents=True, exist_ok=True)
    if sys.platform == "win32":
        os.startfile(str(path))  # type: ignore[attr-defined]
    elif sys.platform == "darwin":
        subprocess.Popen(["open", str(path)])
    else:
        subprocess.Popen(["xdg-open", str(path)])


# MARK: - Local Desktop Web Server (127.0.0.1 + per-session token)


class StudioState:
    def __init__(self) -> None:
        self.token = secrets.token_hex(32)
        self.builtin_voices = load_builtin_voices()
        self.prefs = load_prefs()
        self.cache: dict[str, dict[str, Any]] = {}
        self.last_export_folder: pathlib.Path | None = None
        self.shutdown_event = threading.Event()

    def all_voices(self) -> list[dict[str, Any]]:
        return self.builtin_voices + list(self.prefs.get("custom_voices", []))

    def voice_name(self, vid: str) -> str:
        for v in self.all_voices():
            if v["id"] == vid:
                return v["name"]
        return vid


def make_handler(state: StudioState):
    ui_html = resource_path("ui.html").read_text(encoding="utf-8").replace("__ECHO_TOKEN__", state.token)

    class Handler(http.server.BaseHTTPRequestHandler):
        def log_message(self, fmt: str, *args: Any) -> None:
            pass

        def _send(self, code: int, body: bytes, ctype: str = "application/json; charset=utf-8") -> None:
            self.send_response(code)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(body)

        def _json(self, code: int, obj: Any) -> None:
            self._send(code, json.dumps(obj, ensure_ascii=False).encode("utf-8"))

        def _authorized(self) -> bool:
            return secrets.compare_digest(self.headers.get("X-Echo-Token", ""), state.token)

        def _read_json(self) -> dict[str, Any]:
            length = int(self.headers.get("Content-Length", "0"))
            if length <= 0 or length > 4_000_000:
                return {}
            return json.loads(self.rfile.read(length).decode("utf-8"))

        def do_GET(self) -> None:
            parsed = urllib.parse.urlparse(self.path)
            if parsed.path in ("/", "/index.html"):
                self._send(200, ui_html.encode("utf-8"), "text/html; charset=utf-8")
                return
            if parsed.path.startswith("/api/audio/"):
                qs = urllib.parse.parse_qs(parsed.query)
                tok = (qs.get("token") or [""])[0]
                if not secrets.compare_digest(tok, state.token):
                    self._json(403, {"ok": False, "error": "unauthorized"})
                    return
                key = parsed.path.split("/api/audio/", 1)[1]
                item = state.cache.get(key)
                if not item:
                    self._json(404, {"ok": False, "error": "not found"})
                    return
                mime = "audio/wav" if item["format"] == "wav" else "audio/mpeg"
                self._send(200, item["audio_bytes"], mime)
                return
            if not self._authorized():
                self._json(403, {"ok": False, "error": "unauthorized"})
                return
            if parsed.path == "/api/bootstrap":
                has_creds = False
                ws = ""
                try:
                    ws, _ = load_credentials()
                    has_creds = True
                except Exception:
                    pass
                self._json(
                    200,
                    {
                        "ok": True,
                        "version": APP_VERSION,
                        "platform": sys.platform,
                        "has_credentials": has_creds,
                        "workspace": ws,
                        "models": SUPPORTED_MODELS,
                        "prefs": state.prefs,
                        "voices": state.all_voices(),
                    },
                )
                return
            self._json(404, {"ok": False, "error": "not found"})

        def do_POST(self) -> None:
            if not self._authorized():
                self._json(403, {"ok": False, "error": "unauthorized"})
                return
            parsed = urllib.parse.urlparse(self.path)
            try:
                body = self._read_json()
                if parsed.path == "/api/credentials":
                    ws = str(body.get("workspace", "")).strip()
                    key = str(body.get("api_key", "")).strip()
                    if not key:
                        _, key = load_credentials()
                    save_credentials(ws, key)
                    if body.get("model"):
                        state.prefs["model"] = str(body["model"]).strip()
                        save_prefs(state.prefs)
                    self._json(200, {"ok": True, "message": "密钥已加密保存（Windows DPAPI / 本机安全存储）"})
                    return

                if parsed.path == "/api/test":
                    t0 = time.monotonic()
                    model = str(body.get("model") or state.prefs.get("model") or DEFAULT_MODEL)
                    voice = str(body.get("voice_id") or "longyan_v3.1")
                    res = synthesize_text("连接正常。", model=model, voice_id=voice, fmt="wav")
                    ms = round((time.monotonic() - t0) * 1000)
                    has_words = bool(res["sentences"] and res["sentences"][0].get("words"))
                    self._json(
                        200,
                        {
                            "ok": True,
                            "title": f"连接正常（耗时 {ms}ms）",
                            "detail": f"模型 {model} / 音色 {voice} 合成正常（{res['total_tokens']} Token{' · 字级时间戳正常' if has_words else ''}）",
                        },
                    )
                    return

                if parsed.path == "/api/prefs":
                    for k in ("model", "output_root", "favorites", "custom_voices"):
                        if k in body:
                            state.prefs[k] = body[k]
                    save_prefs(state.prefs)
                    self._json(200, {"ok": True, "prefs": state.prefs, "voices": state.all_voices()})
                    return

                if parsed.path == "/api/synth":
                    text = str(body.get("text", "")).strip()
                    fmt = str(body.get("format", "wav")).lower()
                    if fmt not in ("wav", "mp3"):
                        fmt = "wav"
                    res = synthesize_text(
                        text=text,
                        model=str(body.get("model") or state.prefs.get("model") or DEFAULT_MODEL),
                        voice_id=str(body.get("voice_id") or "longyan_v3.1"),
                        fmt=fmt,
                        rate=float(body.get("rate", 1.0)),
                        pitch=float(body.get("pitch", 1.0)),
                        instruction=str(body.get("instruction", "")),
                        word_timestamp_enabled=bool(body.get("word_timestamp_enabled", True)),
                    )
                    clip_id = secrets.token_hex(8)
                    state.cache[clip_id] = res
                    if len(state.cache) > 40:
                        state.cache.pop(next(iter(state.cache)))
                    self._json(
                        200,
                        {
                            "ok": True,
                            "clip_id": clip_id,
                            "audio_url": f"/api/audio/{clip_id}?token={state.token}",
                            "format": res["format"],
                            "duration_ms": res["duration_ms"],
                            "total_tokens": res["total_tokens"],
                            "sentences": res["sentences"],
                        },
                    )
                    return

                if parsed.path == "/api/export":
                    blocks = body.get("blocks") or []
                    fmt = str(body.get("format", "wav")).lower()
                    mode = str(body.get("mode", "merged"))
                    gap = float(body.get("gap_seconds", 0.25))
                    project = str(body.get("project_name", "科普视频配音")).strip() or "配音"
                    model = str(body.get("model") or state.prefs.get("model") or DEFAULT_MODEL)
                    out_root = pathlib.Path(
                        os.path.expanduser(str(state.prefs.get("output_root") or default_output_root()))
                    )
                    segs: list[dict[str, Any]] = []
                    for blk in blocks:
                        text = str(blk.get("text", "")).strip()
                        if not text:
                            continue
                        clip_id = str(blk.get("clip_id") or "")
                        res = state.cache.get(clip_id)
                        if not res or res["format"] != fmt:
                            res = synthesize_text(
                                text=text,
                                model=model,
                                voice_id=str(blk.get("voice_id") or "longyan_v3.1"),
                                fmt=fmt,
                                rate=float(blk.get("rate", 1.0)),
                                pitch=float(blk.get("pitch", 1.0)),
                                instruction=str(blk.get("instruction", "")),
                                word_timestamp_enabled=True,
                            )
                        vid = str(blk.get("voice_id") or "longyan_v3.1")
                        segs.append(
                            {
                                "note": str(blk.get("note", "")),
                                "text": text,
                                "voice_id": vid,
                                "voice_name": state.voice_name(vid),
                                "target_seconds": blk.get("target_seconds"),
                                "result": res,
                            }
                        )
                    if not segs:
                        raise ValueError("请先输入配音文案")
                    bundle = export_bundle(
                        segs, out_root, project, fmt=fmt, mode=mode, gap_seconds=gap,
                        write_txt=bool(body.get("write_txt", True)),
                        write_srt=bool(body.get("write_srt", True)),
                        write_json=bool(body.get("write_json", True)),
                    )
                    state.last_export_folder = pathlib.Path(bundle["folder"])
                    if bundle.get("audio_path"):
                        mid = secrets.token_hex(8)
                        state.cache[mid] = {
                            "audio_bytes": pathlib.Path(bundle["audio_path"]).read_bytes(),
                            "format": fmt,
                        }
                        bundle["master_audio_url"] = f"/api/audio/{mid}?token={state.token}"
                    self._json(200, bundle)
                    return

                if parsed.path == "/api/open-folder":
                    target = state.last_export_folder or pathlib.Path(
                        os.path.expanduser(str(state.prefs.get("output_root") or default_output_root()))
                    )
                    open_folder_native(target)
                    self._json(200, {"ok": True})
                    return

                if parsed.path == "/api/shutdown":
                    self._json(200, {"ok": True})
                    threading.Thread(target=state.shutdown_event.set, daemon=True).start()
                    return

                self._json(404, {"ok": False, "error": "unknown endpoint"})
            except BailianError as e:
                self._json(400, {"ok": False, "error": str(e), "title": e.summary, "detail": e.suggestion})
            except Exception as e:
                self._json(400, {"ok": False, "error": str(e)})

    return Handler


def launch_app_window(url: str) -> None:
    if sys.platform == "win32":
        candidates = [
            shutil.which("msedge"),
            r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
            r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
            shutil.which("chrome"),
            r"C:\Program Files\Google\Chrome\Application\chrome.exe",
            r"C:\Program Files (x86)\Google\Chrome\Application\chrome.exe",
        ]
        for exe in candidates:
            if exe and os.path.exists(exe):
                try:
                    subprocess.Popen([exe, f"--app={url}", "--window-size=1160,760"])
                    return
                except Exception:
                    pass
    webbrowser.open(url)


def run_gui() -> None:
    state = StudioState()
    socketserver.TCPServer.allow_reuse_address = True
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), make_handler(state))
    port = server.server_address[1]
    url = f"http://127.0.0.1:{port}/"
    t = threading.Thread(target=server.serve_forever, daemon=True)
    t.start()
    launch_app_window(url)
    try:
        while not state.shutdown_event.is_set():
            time.sleep(0.3)
    except KeyboardInterrupt:
        pass
    finally:
        server.shutdown()
        server.server_close()


# MARK: - CLI Mode (for AI Direct Invocation on Windows/Linux)


def parse_flags(args: list[str]) -> dict[str, str]:
    out: dict[str, str] = {}
    i = 0
    while i < len(args):
        if args[i].startswith("--"):
            k = args[i][2:]
            if i + 1 < len(args) and not args[i + 1].startswith("--"):
                out[k] = args[i + 1]
                i += 2
            else:
                out[k] = "true"
                i += 1
        else:
            i += 1
    return out


def run_cli(args: list[str]) -> int:
    cmd = args[0]
    flags = parse_flags(args[1:])
    if cmd in ("help", "-h", "--help"):
        print(
            "EchoCode Voice Studio CLI (Windows / Cross-platform)\n"
            "用法:\n"
            "  EchoCode.exe                        启动配音工作台桌面界面\n"
            "  EchoCode.exe voices [--search 词]   列出内置 88 个百炼 3.1 音色\n"
            "  EchoCode.exe test                   测试百炼连接与密钥状态\n"
            "  EchoCode.exe synth --text \"文案\" [--text-file f.txt] [--voice longyan_v3.1]\n"
            "                     [--rate 1.0] [--pitch 1.0] [--tone \"...\"] [--format wav|mp3] [--out 目录] [--name 标题]"
        )
        return 0
    if cmd == "voices":
        q = flags.get("search", "").lower()
        voices = load_builtin_voices() + list(load_prefs().get("custom_voices", []))
        if q:
            voices = [
                v for v in voices
                if q in (f"{v['name']} {v['id']} {v['gender']} {v['traits']} {v['scenario']} {v['category']}").lower()
            ]
        print(json.dumps({"count": len(voices), "voices": voices}, ensure_ascii=False, indent=2))
        return 0
    if cmd == "test":
        try:
            t0 = time.monotonic()
            model = flags.get("model", DEFAULT_MODEL)
            voice = flags.get("voice", "longyan_v3.1")
            res = synthesize_text("连接正常。", model=model, voice_id=voice, fmt="wav")
            ms = round((time.monotonic() - t0) * 1000)
            print(json.dumps({"ok": True, "latency_ms": ms, "model": model, "voice": voice, "total_tokens": res["total_tokens"]}, ensure_ascii=False, indent=2))
            return 0
        except Exception as e:
            print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False, indent=2), file=sys.stderr)
            return 1
    if cmd == "synth":
        try:
            text = flags.get("text", "")
            if flags.get("text-file"):
                text = pathlib.Path(flags["text-file"]).expanduser().read_text(encoding="utf-8")
            text = text.strip()
            if not text:
                raise ValueError("请通过 --text 或 --text-file 提供待配音文案")
            voice_id = flags.get("voice", "longyan_v3.1")
            model = flags.get("model", DEFAULT_MODEL)
            fmt = flags.get("format", "wav").lower()
            rate = float(flags.get("rate", "1.0"))
            pitch = float(flags.get("pitch", "1.0"))
            tone = flags.get("tone", "")
            name = flags.get("name") or text[:12]
            out_root = pathlib.Path(flags["out"]).expanduser() if flags.get("out") else default_output_root()
            res = synthesize_text(text, model=model, voice_id=voice_id, fmt=fmt, rate=rate, pitch=pitch, instruction=tone)
            voices = load_builtin_voices()
            vname = next((v["name"] for v in voices if v["id"] == voice_id), voice_id)
            bundle = export_bundle(
                [{"note": "", "text": text, "voice_id": voice_id, "voice_name": vname, "result": res}],
                out_root, name, fmt=fmt, mode="merged",
            )
            print(
                json.dumps(
                    {
                        "ok": True,
                        "folder": bundle["folder"],
                        "audio_path": bundle["audio_path"],
                        "timestamps_txt": bundle["timestamps_txt"],
                        "subtitles_srt": bundle["subtitles_srt"],
                        "timeline_json": bundle["timeline_json"],
                        "total_duration_ms": bundle["total_duration_ms"],
                        "total_duration_clock": bundle["total_duration_clock"],
                        "total_tokens": res["total_tokens"],
                        "sentence_count": len(bundle["sentences"]),
                    },
                    ensure_ascii=False,
                    indent=2,
                )
            )
            return 0
        except Exception as e:
            print(json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False, indent=2), file=sys.stderr)
            return 1
    print(f"未知命令: {cmd}", file=sys.stderr)
    return 1


def main() -> None:
    if len(sys.argv) > 1:
        sys.exit(run_cli(sys.argv[1:]))
    run_gui()


if __name__ == "__main__":
    main()
