#!/usr/bin/env python3
"""Unit & integration tests for the Windows / cross-platform EchoCode Voice Studio."""

import base64
import json
import pathlib
import struct
import tempfile
import unittest

import echo_studio as es


def make_wav(duration_ms: int, sample_rate: int = 24000) -> bytes:
    samples = sample_rate * duration_ms // 1000
    pcm_len = samples * 2
    header = struct.pack(
        "<4sI4s4sIHHIIHH4sI",
        b"RIFF", 36 + pcm_len, b"WAVE", b"fmt ", 16, 1, 1,
        sample_rate, sample_rate * 2, 2, 16, b"data", pcm_len,
    )
    return header + bytes([0x10] * pcm_len)


class WindowsStudioTests(unittest.TestCase):
    def test_voice_catalog_88_unique(self) -> None:
        voices = es.load_builtin_voices()
        self.assertEqual(len(voices), 88)
        self.assertEqual(voices[0]["id"], "longyan_v3.1")
        self.assertEqual(len({v["id"] for v in voices}), 88)

    def test_instruction_weighted_clamping(self) -> None:
        self.assertEqual(es.weighted_length("你好ab"), 6)
        clamped = es.clamp_instruction("语" * 60, 100)
        self.assertEqual(len(clamped), 50)
        self.assertEqual(es.weighted_length(clamped), 100)

    def test_bailian_payload_and_errors(self) -> None:
        p = es.build_bailian_payload(
            text="大家好", model="qwen-audio-3.1-tts-flash", voice_id="anmingyuan_v3.1",
            fmt="mp3", rate=1.25, pitch=0.95, instruction="用科普语气", word_timestamp_enabled=True,
        )
        self.assertEqual(p["input"]["voice"], "anmingyuan_v3.1")
        self.assertEqual(p["input"]["format"], "mp3")
        self.assertEqual(p["input"]["rate"], 1.25)
        self.assertEqual(p["input"]["pitch"], 0.95)
        self.assertTrue(p["input"]["word_timestamp_enabled"])

        e401 = es.BailianError.classify(401, "InvalidApiKey", "bad key")
        self.assertIn("无效或已过期", e401.summary)
        e_quota = es.BailianError.classify(403, "AllocationQuota.FreeTierOnly", "exhausted")
        self.assertIn("免费额度", e_quota.summary)

    def test_sse_word_timestamp_normalization(self) -> None:
        wav_a = make_wav(1000)
        wav_b = make_wav(1200)
        pcm_b = wav_b[44:]
        # Simulate Bailian SSE where sentence 1 resets begin_time to 0
        events = [
            {"output": {"type": "sentence-begin", "original_text": "第一句。", "sentence": {"index": 0, "words": []}}},
            {"output": {"type": "sentence-synthesis", "audio": {"data": base64.b64encode(wav_a).decode()}, "sentence": {"index": 0, "words": [{"text": "第一句", "begin_time": 0, "end_time": 980}]}}},
            {"output": {"type": "sentence-end", "original_text": "第一句。", "sentence": {"index": 0, "words": [{"text": "第一句", "begin_time": 0, "end_time": 980}]}}, "usage": {"total_tokens": 20}},
            {"output": {"type": "sentence-begin", "original_text": "第二句。", "sentence": {"index": 1, "words": []}}},
            {"output": {"type": "sentence-synthesis", "audio": {"data": base64.b64encode(pcm_b).decode()}, "sentence": {"index": 1, "words": [{"text": "第二句", "begin_time": 0, "end_time": 1150}]}}},
            {"output": {"type": "sentence-end", "original_text": "第二句。", "sentence": {"index": 1, "words": [{"text": "第二句", "begin_time": 0, "end_time": 1150}]}}, "usage": {"total_tokens": 45}},
        ]
        raw = "\n".join("data:" + json.dumps(e, ensure_ascii=False) for e in events).encode("utf-8")
        res = es.parse_sse_response(raw, "第一句。第二句。", "wav", 24000)
        self.assertEqual(res["duration_ms"], 2200)
        self.assertEqual(len(res["sentences"]), 2)
        self.assertEqual(res["sentences"][0]["begin_ms"], 0)
        self.assertEqual(res["sentences"][1]["begin_ms"], 1000)
        self.assertEqual(res["sentences"][1]["end_ms"], 2150)

    def test_wav_concat_and_export_bundle(self) -> None:
        wav_a = make_wav(1000)
        wav_b = make_wav(1500)
        stitched = es.concatenate_wav([wav_a, wav_b], gap_ms=500)
        self.assertEqual(es.measure_wav_duration_ms(stitched), 3000)

        with tempfile.TemporaryDirectory() as td:
            res_a = {
                "audio_bytes": wav_a, "format": "wav", "sample_rate": 24000, "duration_ms": 1000,
                "sentences": [{"index": 0, "text": "开场第一句。", "begin_ms": 0, "end_ms": 1000, "duration_ms": 1000, "words": []}],
                "model": es.DEFAULT_MODEL, "rate": 1.0, "pitch": 1.0, "instruction": "",
            }
            res_b = {
                "audio_bytes": wav_b, "format": "wav", "sample_rate": 24000, "duration_ms": 1500,
                "sentences": [{"index": 0, "text": "第二句演示。", "begin_ms": 0, "end_ms": 1500, "duration_ms": 1500, "words": []}],
                "model": es.DEFAULT_MODEL, "rate": 1.1, "pitch": 1.0, "instruction": "",
            }
            bundle = es.export_bundle(
                [
                    {"note": "开场", "text": "开场第一句。", "voice_id": "longyan_v3.1", "voice_name": "龙颜", "target_seconds": 1.0, "result": res_a},
                    {"note": "演示", "text": "第二句演示。", "voice_id": "anmingyuan_v3.1", "voice_name": "安明远", "target_seconds": 1.0, "result": res_b},
                ],
                pathlib.Path(td), "跨平台测试", fmt="wav", mode="both", gap_seconds=0.5,
            )
            self.assertEqual(bundle["total_duration_ms"], 3000)
            self.assertTrue(pathlib.Path(bundle["audio_path"]).exists())
            self.assertIn("00:00:01,500 --> 00:00:03,000", bundle["srt_text"])
            self.assertIn("超长 +0.50s", bundle["timestamps_text"])


if __name__ == "__main__":
    unittest.main()
