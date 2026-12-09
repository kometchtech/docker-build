# Knot DNS 3.6.3 リサーチレポート

> 調査日: 2026-12-09

## 概要

CZ.NIC が 2026年12月9日に **Knot DNS 3.6.3** をリリースした。GitHub のタグ `v3.6.3`（コミット `ffe6e46`）と公式リリースディレクトリの tarball で確認済みだが、調査時点では公式サイトのトップ／ダウンロードページはまだ 3.6.2 のままで、ニュース記事も未公開（リリース直後のため反映遅れ）。本次は **ML-DSA-44（Post-Quantum DNSSEC）署名サポート**と、**QUIC/TLS 関連を中心とした多数のクラッシュ修正**が目玉で、NEWS に明示的な `Security:` セクションはないものの、実質的に堅牢化リリースといえる。3.6.2（2026-10-21）から約7週間でのパッチリリース。

## 詳細

### リリース情報

- バージョン: Knot DNS 3.6.3（Current Stable Branch 3.6 のパッチリリース）
- リリース日: 2026-12-09（GitHub タグは 09 Dec 11:33、commit `ffe6e46a77b33879e4b47645eea843542b8e3e7d`、タグ付け者 salzmdan）
- 直近リリース: 3.6.2（2026-10-21、セキュリティ修正版）→ 3.6.3（2026-12-09）
- ソース配布物:
  - `https://knot-dns.nic.cz/release/knot-3.6.3.tar.xz`（2026-12-09 11:45、1,914,628 bytes）
  - `.asc` / `.sha256` も同ディレクトリに配置済み
  - mirror: `https://secure.nic.cz/files/knot-dns/knot-3.6.3.tar.xz`
  - SHA256: `f757bdb6fe77c9818c503b7bdd6f7e11618cd26b4bcc00dbadb314b3b5fbfcdd`
- 公式サイトの状況（調査時点）: トップページの News と Download ページは 3.6.2 を「Current Stable」と表示。ニュース記事 URL（`2026-12-09-version-363.html`）は 404。**タグ付き NEWS とリリースディレクトリが最も信頼できる情報源**。

### 主な改善点（NEWS より、全12件）

| 項目 | 内容 |
|------|------|
| Post-Quantum DNSSEC | `policy.algorithm` で **ML-DSA-44** DNSKEY アルゴリズムをサポート（knotd / libknot 両方） |
| 暗号通信 | TLS/QUIC の優先グループを `GROUP-X25519` から `GROUP-X25519-MLKEM768`（利用可能な場合）に置き換え → ハイブリッド鍵交換 |
| QUIC セッション | セッションチケット寿命を 600 秒に短縮、寿命処理の不備を修正、DoT で 2 枚送信される問題を修正 |
| DDNS over QUIC | 0-RTT クエリを EDE コード `Too Early` で拒否（3.6.1 の TLS 版に続く QUIC 版の明確化） |
| EDNS | kdig が EDNS(0) **CO フラグ**をサポート（`+coflag`） |
| レート制限 | mod-rrl で集約先を設定可能に（`aggregation-ipv4` / `aggregation-ipv6`） |
| DNSSEC 运用 | `zone status` が適切な場合に master-serial を表示。空の TSIG シークレットを設定不可に |
| ツール | keymgr の `keystore-test` / `keystore-bench` を拡張 |
| ライブラリ | libknot の DELEGPARAM コードを 54 に更新、埋め込み libngtcp2 を **1.26.0** にアップグレード |
| 堅牢性 | 複数箇所でのメモリ確保失敗時のエラー処理を改善 |

### バグ修正（NEWS より、全16件）

| 区分 | 主な修正 |
|------|----------|
| サーバークラッシュ・ハング | 外部検証保留中のシャットダウンブロック、ゾーン DB 未設定時の assert 失敗、ゾーン初期ロードと zoneDB リロードの競合（ときどきハング）、NSEC3 を DDNS で更新した際のクラッシュ（Dario Pasquini 氏報告） |
| データ整合性 | DDNS による RRSet TTL 変更が無視される問題、hybrid zone update 時の TTL 不一致処理の不備 |
| DNS-over-QUIC / TLS | 多数の QUIC 処理の不具合（PQ Crypta 氏報告）、発信 DoQ クエリの message ID が非ゼロ、kdig の DoH が指定 TLS priority を無視、kdig が `@` で指定したアドレスを TLS サーバー名として送信 |
| mod-cookies | 有効な server cookie が更新されない問題、シリアル番号演算の欠落（いずれも Ziyue Dang 氏報告。3.6.2 リリース後にメーリングリストで報告されていた件が解消） |
| ビルド | hiredis ライブラリの検出が不十分 |

### セキュリティ面の位置づけ

- 3.6.3 の NEWS には `Security:` セクションはない（3.6.2 はメーリングリストで「security bug fix versions」と明言されていた）。ただしクラッシュ／DoQ 関連の修正が多く、実運用では向上の余地が大きい。
- 直近の CVE 状況:
  - **CVE-2026-144473**（CVSS 7.3 High、生成 TLS 鍵のシンボリックリンク追従によるローカル権限昇格）は 3.4.1〜3.5.8 / 3.6.0 が影響範囲で、**3.5.9 / 3.6.1 で修正済み**。3.6.3 はその後のブランチなので影響しない。
  - CVE-2026-39155（mod-onlinesign の NSEC owner 誤計算、3.4.10 / 3.5.4 で修正）も 3.6.x には影響しない。
- ML-DSA-44 は IANA でアルゴリズム番号 **18**（`MLDSA44`）が割り当て済み。仕様は Internet-Draft（`draft-westerbaan-dnssec-mldsa`）で、1.1.1.1 が 2026年9月から検証をデフォルト有効化している。署名側の実装が進んだことで、PQ DNSSEC のテストがしやすくなった。

### 技術スタック・動作環境

- C 言語実装の権威 DNS サーバー（CZ.NIC、ライセンスは 3.5.0 以降 GPL-2.0-or-later）
- 対応トランスポート: UDP/TCP、DoT、DoH、DoQ（QUIC）、XDP
- ビルド要件の注意: GnuTLS 3.6.12 以上（3.6.0 で最低バージョン引き上げ）。3.6.0 で LMDB 1.0 形式への自動移行機能が入っており、0.9 → 1.x 移行時は DB への排他アクセスとバックアップ推奨。
- libdnssec は libknot に統合済み（3.6.0 以降）。埋め込み libngtcp2 は 1.26.0。
- 3.6.3 の NEWS に互換性変更（`Compatibility:`）の項目はなし → 3.6.2 からの設定変更は基本的に不要。

### 関連ツール・比較対象

| ツール | 特徴 | 向いているケース |
|--------|------|-----------------|
| Knot DNS 3.6.3 | 権威専用。本次は PQ DNSSEC 署名（ML-DSA-44）と QUIC 堅牢化 | 権威サーバー、DNSSEC 自動署名、DoQ/DoT 配信 |
| Knot DNS 3.6.2 | 直近のセキュリティ修正版（ZONEMD 検証・catalog 更新など） | 3.6.3 へのアップグレード候補 |
| Knot DNS 3.5.10 | Previous Stable（EOL Q3 2027）。新機能なし・重要修正のみ | 保守運用を優先する場合 |
| Knot Resolver | キャッシュ付きフルリゾルバ（C + LuaJIT）。別プロダクトでバージョン体系も別（6.x 系） | 再帰リゾルバ |
| Unbound 1.26.3 / BIND 9 / PowerDNS Auth | 他実装。Unbound 1.26.3 は同日に 11 CVE 修正のセキュリティリリース | 構成比較時 |

### 導入・使い始め方

- 本リポジトリ（docker-build）での適用は `knot/VERSION` を `3.6.2` → `3.6.3` に変更するだけ。Dockerfile は `https://secure.nic.cz/files/knot-dns/knot-${VERSION}.tar.xz` をダウンロードし、公式 `.sha256` で検証する構成で、3.6.3 の tarball と checksum は確認済み。
- 3.6.2 → 3.6.3 は同じ 3.6 ブランチ内で、NEWS に互換性変更なし。既存設定／LMDB データベースはそのまま利用可能。
- ソースからビルドする場合の例:

```sh
wget https://knot-dns.nic.cz/release/knot-3.6.3.tar.xz
echo "f757bdb6fe77c9818c503b7bdd6f7e11618cd26b4bcc00dbadb314b3b5fbfcdd  knot-3.6.3.tar.xz" | sha256sum -c -
tar Jxf knot-3.6.3.tar.xz
```

- 新機能を使う場合: `policy.algorithm mldsa44`（要 GnuTLS/暗号ライブラリ側の対応確認）、`kdig +coflag`、`mod-rrl` の `aggregation-ipv4`/`aggregation-ipv6`。

## 情報源

- [Knot DNS 公式サイト](https://www.knot-dns.cz/) - 調査時点では 3.6.2 が最新ニュースとして表示（未反映）
- [Knot DNS Download](https://www.knot-dns.cz/download/) - Current Stable は 3.6.2 / EOL Q3 2028 と記載（更新待ち）
- [CZ-NIC/knot Tags (GitHub)](https://github.com/CZ-NIC/knot/tags) - `v3.6.3` が 2026-12-09 にタグ付け、commit `ffe6e46`
- [v3.6.3 の NEWS](https://raw.githubusercontent.com/CZ-NIC/knot/v3.6.3/NEWS) - 3.6.3 の完全な改善／バグ修正リスト
- [Knot DNS リリースディレクトリ](https://knot-dns.nic.cz/release/) - tarball / .asc / .sha256 の配置を確認
- [Knot DNS 3.6.2 and 3.5.10 releases (メーリングリスト)](https://lists.nic.cz/hyperkitty/list/knot-dns-users@lists.nic.cz/thread/VRYGMDSGS7QXYGL3OM3HULDFKLN375JK/) - 前回がセキュリティリリースだったことの確認
- [CVE-2026-144473 (Vulnerability-Lookup)](https://cvepremium.circl.lu/vuln/cve-2026-144473) - 3.6.1 で修正済みのローカル権限昇格
- [PQC in DNSSEC](https://fieldguide.lamarrlabs.com/PQC-in-DNSSEC) - ML-DSA-44（algorithm 18）と 1.1.1.1 の検証対応の背景

## 所感・次のアクション

- ユーザーの情報は**事実**。検索エンジンでは「最新 3.6.2」と出るが、GitHub タグと公式リリースディレクトリで 3.6.3 を確認できた。公式サイトの反映はこれから。
- 3.6.3 の目玉は ML-DSA-44 署名対応。1.1.1.1 が検証側を先に動かしているので、権威側の選択肢が増えた形。ただし仕様はまだ Internet-Draft で、ルートを含む完全な PQ 信頼チェーンはまだ先。
- DoQ/QUIC 利用環境では修正点が多い（session ticket、0-RTT、message ID、TLS priority、SNI、QUIC 全般）。本リポジトリの Dockerfile は `--enable-quic` 有効なので、アップグレードの恩恵を受けられる構成。
- mod-cookies の 2 件は 3.6.2 利用者から報告されていたもので、3.6.3 で解消。cookie を有効にしている場合は更新理由になる。
- 調査時点で本リポジトリの `knot/VERSION` は `3.6.2` だったが、**3.6.3 への更新を実施済み**（issue [#229](https://github.com/kometchtech/docker-build/issues/229)）。チェックサムは Dockerfile が自動取得するため VERSION 変更のみで可。README のバージョン表記も合わせて更新。
- 関連して調べると良さそう: 3.6.3 の ML-DSA-44 を実際に署名・検証する手順、3.7.dev ブランチの動向、Docker Hub `cznic/knot:3.6` タグの更新タイミング。
