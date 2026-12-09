# Unbound 1.26.3 リサーチレポート

> 調査日: 2026-12-09

## 概要

NLnet Labs が 2026年12月9日に **Unbound 1.26.3** をリリースした（公式ダウンロードページ・GitHub Releases ともに確認済み）。これは機能追加ではなく、**11件の CVE をまとめて修正したセキュリティリリース**で、直近の 1.26.2（2026-10-21）から約7週間での追加リリースとなる。特に重大なのは DNS-over-QUIC（DoQ）Ack コールバックとストリーム jostling における**任意コード実行（Critical）2件**で、DoQ を有効にしている環境は最優先でアップグレードすべきである。アップグレードが困難な場合は個別パッチおよび combined パッチが公開されている。

## 詳細

### リリース情報

- バージョン: 1.26.3（Windows 版を含むフルリリース）
- リリース日: 2026-12-09（GitHub Releases は 09 Dec 10:20、タグ `release-1.26.3`）
- コミット: `23ce5c3b5d2e28160abe81a5cb9cc2741ca4f5f6`
- 署名: OpenPGP  signing key G2（2026-01-01 から使用）
  - User ID: `NLnet Labs releases signing key G2 <releases@nlnetlabs.nl>`
  - Key ID: `A144 323D EAAC DF45`
  - Fingerprint: `2310 1869 0C4D 903E F419 146A A144 323D EAAC DF45`
- 配布物: ソース tar.gz / sha1 / sha256 / pgp sig、Windows インストーラー（64/32bit）、バイナリ zip（64/32bit）

### 修正された CVE 一覧（全11件）

| CVE | 概要 | 深刻度 | 影響バージョン | 備考（前提条件など） |
|-----|------|--------|----------------|---------------------|
| CVE-2026-133557 | DoQ の Ack コールバックにおける任意コード実行 | **Critical** | 1.22.0〜1.26.2 | `--with-libngtcp2` + `quic-port` 設定が必要。2バイト長プレフィックスの accounting 誤りで解放済みメモリを再送に参照 |
| CVE-2026-133569 | DoQ ストリームの jostling 時における任意コード実行 | **Critical** | 1.22.0〜1.26.2 | DoQ 有効時。同一 stream ID の別コネクションのストリームを誤って解放し、解放済みポインタ経由で書き込み |
| CVE-2026-129515 | 空の CNAME RRset を含む ANY / RRSIG クエリでクラッシュ | High | 〜1.26.2 | 権威サーバーを支配する攻撃者が 1 個の細工レスポンスでリゾルバをクラッシュさせられる |
| CVE-2026-131913 | 空理由の CONNECTION_CLOSE で DoQ ログパスがクラッシュ | High | 1.22.0〜1.26.2 | DoQ 有効 + verbosity 3 以上。NULL ポインタ参照 |
| CVE-2026-129554 | ストリーム配送のクエリが jostle された際の heap use-after-free | Medium | 〜1.26.2 | TCP/DoT/DoH/DoQ。IIJ の Kenichi Suzuki 氏報告、JPCERT/CC が調整 |
| CVE-2026-133572 | DNSCrypt の cleartext エラーパスで未初期化ヒープメモリがリーク | Medium | 1.9.0〜1.26.2 | `--enable-dnscrypt` + `dnscrypt:` 設定が必要 |
| CVE-2026-134904 | `fast_reload` + `respip` + `tags` の組み合わせでクラッシュ | Medium | 1.23.0〜1.26.2 | verbosity >= 4 または `inform` tag action 使用時 |
| CVE-2026-134909 | TCP 送信の競合状態による DoS | Medium | 1.13.0〜1.26.2 | アップストリーム(server)を支配する攻撃者が同一 DNS ID の早期応答で競合を発生させる |
| CVE-2026-134918 | `fast_reload` + 論理的に不正な設定でクラッシュ | Medium | 1.23.0〜1.26.2 | 設定解析後に検出される不正値で ACL が差し替わったまま become dangling pointer |
| CVE-2026-137154 | `tcp-connection-limit` による DoS | Medium | 1.23.0〜1.26.2 | 上限到達時のクローズ済みコネクションの account 漏れ。reload/fast_reload 時に UAF |
| CVE-2026-134912 | DNS64 PTR クエリの大文字小文字比較による合成の一部拒否 | Low | 1.5.0〜1.26.2 | `ip6.arpa.` の非小文字表記で合成をバイパスし、負の TTL の間ずっと合成が抑制される |

### 技術スタック・動作環境

- C 言語実装の DNS リゾルバ（キャッシュ付きフルリゾルバ / 権威サーバー機能も持つ）
- 関連オプション/機能: DNS-over-QUIC (`--with-libngtcp2`)、DNS-over-TLS、DNS-over-HTTPS (`--with-libnghttp2`)、DNSCrypt (`--enable-dnscrypt`)、DNSSEC 検証、RPZ / respip、DNS64、`fast_reload`（unbound-control の no-pause オプション `+p`）
- Linux / BSD / Windows（64bit・32bit バイナリを公式配布）
- 署名鍵は 2026年1月1日から G2 键に切り替わっている（古い鍵で検証すると失敗する点に注意）

### 関連ツール・比較対象

| ツール | 特徴 | 向いているケース |
|--------|------|-----------------|
| Unbound 1.26.3 | 本次は 11 CVE のセキュリティ修正。DoQ 系 2 件が Critical | 再帰リゾルバ、DNSSEC 検証、DoH/DoT/DoQ 対応 |
| Unbound 1.26.2 | 2026-10-21 リリース。5 CVE 修正（DoQ path migration UAF、DNSSEC バイパス、キャッシュポイズニング等） | 1.26.3 へ速やかに更新すべき |
| BIND 9 / Knot Resolver / PowerDNS Recursor | 他実装。本次の CVE は Unbound 固有 | 構成の比較検討時 |

直近のセキュリティリリース周期性: 1.26.1（2026-09-16、9 CVE）→ 1.26.2（2026-10-21、5 CVE）→ 1.26.3（2026-12-09、11 CVE）。約1〜2か月ごとの security-only リリースが続いている。

### 導入・使い始め方

- ソース: `https://nlnetlabs.nl/downloads/unbound/unbound-1.26.3.tar.gz`（sha256 等で検証、署名は G2 键で検証）
- パッケージマネージャ: 各ディストリビューションが追いつき次第更新（`apt upgrade unbound` / `dnf update unbound` 等）
- アップグレード不能時: 個別パッチ（`patch_CVE-2026-xxxx.diff`）または combined パッチを適用
  - `patch -p1 < patch-combined_with_v1-1.26.3.diff`（コード改善・テスト同梱版）
  - `patch -p1 < patch-combined_v1-1.26.3.diff`（minimal 版）
- 設定面の緩和策: DoQ を使っていない場合は `quic-port` を設定しない／`--with-libngtcp2` なしでビルドすることで Critical 2件の影響を回避できる

## 情報源

- [Unbound - Download (公式)](https://nlnetlabs.nl/projects/unbound/download/) - 1.26.3 が Current version、Date: 9 December, 2026 と明記
- [Unbound 1.26.3 リリースノート (GitHub)](https://github.com/NLnetLabs/unbound/releases/tag/release-1.26.3) - 11 CVE の完全な修正リストと署名情報
- [Unbound Security Advisories](https://nlnetlabs.nl/projects/unbound/security-advisories/) - 各 CVE の深刻度・影響範囲・技術的解説・パッチリンク
- [NLnetLabs/unbound releases](https://github.com/NLnetLabs/unbound/releases) - 1.26.0〜1.26.3 のリリース履歴

## 所感・次のアクション

- ユーザーの情報は**事実**。検索エンジンのスニペットには「最新 1.26.2」と出るが、これは公式サイト側のインデックスが更新されていないだけで、公式ページと GitHub の両方で 1.26.3 を確認できた。
- 注目点 1: Critical 2件はいずれも **DoQ（DNS-over-QUIC）有効時のみ**。DoQ 無効環境では即座の RCE リスクは低いが、他の DoS/UAF 系は広く影響する。
- 注目点 2: 報告者に Anthropic / OpenAI Security Research / Perplexity などの AI 企業研究者が名を連ねており、また日本からは IIJ の鈴木氏（JPCERT/CC 調整）が CVE-2026-129554 を報告している。
- 注目点 3: `fast_reload` 関連が 3 件（CVE-2026-134904 / 134918 / 137154）と多く、no-pause（`+p`）リロードを常用している運用は見直し候補。
- 試すなら: 自環境の `unbound -V` でバージョンと DoQ/DNSCrypt 対応の有無を確認 → 該当すれば 1.26.3 へ更新。
- 関連して調べると良さそう: 自ディストリビューションの unbound パッケージ更新状況、DoQ を本番で使うべきか（直近の CVE 多発の理由）、`fast_reload +p` の運用実態。
