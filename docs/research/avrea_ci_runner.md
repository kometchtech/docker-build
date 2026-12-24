# Avrea CI ランナーへの移行可否 リサーチレポート

> 調査日: 2026-12-24
> 対象PR: https://github.com/kometchtech/docker-build/pull/238

## 結論（要約）

- **コスト面では最適化されない。** 本リポジトリは公開リポジトリのため、GitHub 標準ランナー
  （x86 / ARM64 とも 4 vCPU）は無料である。Avrea は無料枠クレジット
  （月 \$12）を超えた分が従量課金となり、現行比でコストは増える。
- **時間面でも、軽量ジョブだけでは最適化されない**（認識どおり）。
  PR #238 が変換対象とした `prepare` / `merge` / Trivy 各ジョブは
  0.1〜0.7 分で、内訳は checkout・レジストリ push・SARIF upload 等の
  固定オーバーヘッドとネットワーク待ちが支配的であり、CPU 性能が効く部分がほぼない。
  短縮効果は数秒オーダーである。
- **最適化の余地があるのは変換対象から漏れている重量ジョブ `build` のみ**であり、
  そこは PR #238 のラベル（2 vCPU）では不足で、4 vCPU ラベル＋
  Avrea colocated cache（`url_v2`）への書き換えが前提になる。
  ベンダーベンチマークの上限値では x86 約 1.5 倍・ARM 約 2 倍の CPU 性能差があるが、
  実測は未実施であり、導入判断には対象を絞った A/B 実測が必要。

## PR #238 の内容と問題点

Avrea bot が作成した PR で、`runs-on: ubuntu-latest` の 5 箇所を
`avrea-ubuntu-latest-2-vcpu` に置換している。

| ワークフロー | ジョブ | 変換前 | PR #238 後 |
|---|---|---|---|
| docker-build.yml | `prepare` | ubuntu-latest | avrea-...-2-vcpu |
| docker-build.yml | `build`（matrix） | amd64=ubuntu-latest / arm64=ubuntu-24.04-arm | **変換なし** |
| docker-build.yml | `merge` | ubuntu-latest | avrea-...-2-vcpu |
| trivy-scan.yml | `prepare` / `dockerfile-config` / `image-scan` | ubuntu-latest | avrea-...-2-vcpu |

問題点:

1. **重量ジョブ `build` が対象外**。条件式
   `runs-on: ${{ matrix.platform == 'linux/amd64' && 'ubuntu-latest' || 'ubuntu-24.04-arm' }}`
   は単純置換できないため bot が触らなかった。結果として、時間の大半を占める
   ジョブに一切効かない（後述の実測で `build` は docker-build ワークフローの
   課金時間の約 96%）。
2. **ブランチ上で CI が一度も発火していない**。docker-build のトリガーは
   `**/Dockerfile*`・`**/VERSION*`・`**/entrypoint.sh` のパスフィルタ付きで、
   ワークフローファイルのみの変更では PR チェックが走らない
   （`gh pr checks 238` は "no checks reported"）。Trivy は schedule / dispatch のみ。
   よって PR #238 には動作実績がなく、このままマージしても検証にはならない。
3. **ラベルが小さすぎる**。GitHub の公開リポジトリ向け標準ランナーは
   4 vCPU / 16 GB であり、Avrea の 2 vCPU / 8 GB はコア数が半分になる。
   Avrea 自身の比較資料も「ベースラインが公開リポジトリのランナーなら
   サイズを明示的に合わせよ」と注意している。並列コンパイル
   （各 Dockerfile の `make -j$(nproc)`、`cargo build` 等）が主体の
   本リポジトリでは、2 vCPU 化はかえって遅くなる可能性がある（後述）。

## 現行 CI の実測（GitHub Actions 実行履歴）

直近の成功 run を集計した（docker-build 20 run / 84 build jobs、Trivy 6 run / 124 jobs）。

### docker-build

| ジョブ | 平均時間 | 備考 |
|---|---|---|
| `prepare` | 約 0.1 分（6 秒） | full-history checkout 3 秒＋スクリプト |
| `build`（amd64 / arm64 合計） | **平均 3.94 分** | 合計 330.7 分（20 run 分） |
| `build` amd64 | 平均 4.11 分（n=42、最大 8.08） | |
| `build` arm64 | 平均 3.77 分（n=42、最大 7.23） | |
| `merge` | 0.43〜0.73 分 | うち manifest push が約 18 秒 |

`build` ジョブのステップ内訳では "Build and push by digest" が全体の約 85〜90%
（例: stork-server amd64 で 311 秒 / 337 秒）。残りは Buildx セットアップ
（6〜11 秒）、Post のキャッシュ export（最大 34 秒）等の固定費。

イメージ別の `build` 平均（amd64+arm64）:

| イメージ | 平均 | 最大 |
|---|---|---|
| dnsdist | 7.41 分 | 8.08 分 |
| pdnsrec（stable/alpha/beta） | 5.93 分 | 7.30 分 |
| stork-server | 5.16 分 | 6.42 分 |
| hickory-dns | 5.10 分 | 5.85 分 |
| coredns | 4.79 分 | 5.83 分 |
| stork-agent | 2.76 分 | 4.07 分 |
| bind | 2.59 分 | 2.88 分 |
| unbound | 1.82 分 | 2.30 分 |
| knot | 2.04 分 | 3.28 分 |
| dnscrypt-proxy | 0.98 分 | 1.05 分 |

### trivy-scan

- 週次実行、26 ジョブ構成（`prepare` + `dockerfile-config` + `image-scan`×24）。
- 各 `image-scan` は平均 0.46 分（0.33〜0.77 分）。内訳は Trivy scan 自体が
  約 12 秒、SARIF upload が約 7 秒、checkout / login / pull が残り。
  ウォールクロックは並列のため約 1 分で、課金時間（合計）は約 12 分/run。

### 軽量ジョブが CPU 性能の恩恵を受けない理由

- `prepare`: checkout と `git ls-files` / Python スクリプトのみ。CPU 負荷なし。
- `merge`: `docker buildx imagetools create` の push ×4 回（GHCR＋Docker Hub）。
  レジストリ往復レイテンシが支配的で、CPU はほぼ使わない。
- `image-scan`: イメージ pull と脆弱性 DB 取得、SARIF upload が主体。
  ジョブ時間の半分以上がセットアップ／通信であり、高速 CPU でも短縮幅は数秒。

## Avrea の仕様と料金（公式ドキュメント確認）

- GitHub-hosted ランナー互換の self-hosted ランナー。ラベルを変えるだけで移行でき、
  イメージは GitHub 公式 runner image ベース（Docker / Go / Python 等プリインストール）。
- 課金は秒単位（分数単位への繰り上げなし）。Pay as you go は月額基本料なし、
  月 \$12 クレジット付き。

| ラベル | vCPU | RAM | 料金/min（x86） | 料金/min（ARM） |
|---|---|---|---|---|
| `avrea-ubuntu-latest-2-vcpu` | 2 | 8 GB | \$0.004 | \$0.012（`...-arm-2-vcpu`） |
| `avrea-ubuntu-latest-4-vcpu-8gb` | 4 | 8 GB | \$0.006 | \$0.018（`...-arm-4-vcpu-8gb`） |
| `avrea-ubuntu-latest-4-vcpu` | 4 | 16 GB | \$0.008 | \$0.024（`...-arm-4-vcpu`） |

比較対象の GitHub 標準ランナーは公開リポジトリでは無料（x86 / ARM64 とも
4 vCPU / 16 GB）。Avrea 公式の対GitHub比較でも「Public repositories:
Standard runners are free」と明記されている。

### CPU 性能（ベンダーが RunsOn のベンチマークを転載したもの）

4 vCPU 同士の比較（PassMark、RunsOn 2026-10-14 結果）:

| | Avrea x86 | GitHub x86 | Avrea ARM | GitHub ARM |
|---|---|---|---|---|
| single-thread | 4,243 | 2,888（1.47 倍） | 4,860 | 1,877（2.59 倍） |
| all-core | 11,174 | 7,510（1.49 倍） | 8,388 | 3,974（2.11 倍） |

注意点:

- 測定元 RunsOn もランナー販売会社であり、Avrea の資料はこれを転載したもの。
  第三者による本ワークフローでの実測ではない。
- **コア数を半分にする 2 vCPU ラベルでは逆転する。** x86 並列コンパイルの
  スループットは Avrea 2 コア ≒ 4,243 相当×2 に対し GitHub 4 コア ≒ 7,510 相当となり、
  約 26% 遅い計算になる。ARM は 2 コアでも GitHub 4 コアと互角程度。
  本リポジトリのビルドは `make -j$(nproc)` / cargo / go build が主体のため、
  コア数は単体性能と同等に重要である。

### Docker キャッシュ

- 現行は `cache-from/to: type=gha, mode=max`＋イメージ×arch 別 scope で、
  既に適切に設定されている（キャッシュエントリは 266 件、直近ページ分で約 2 GB）。
- Avrea では `type=gha` のままでは **x86 は GitHub の遠隔キャッシュへフォールバック
  （遅い）し、ARM はビルドが失敗する**。colocated cache を使うには
  `url_v2=https://cache.avrea.com/` の付加が必須（公式 Docker cache ドキュメント）。
- colocated cache の効果: RunsOn のキャッシュベンチ（4 GB restore）で
  Avrea 14 秒 vs GitHub 34 秒。現行でも Post の cache export に最大 34 秒かかっており、
  `build` 1 ジョブあたり数十秒の短縮余地はある。ただし初回は Avrea 側キャッシュが
  空であり、既存の GitHub キャッシュは移行しないため、最初の run 群は遅くなる。
- さらに persistent disk（\$0.50/GB/月、別途）で Docker イメージ／BuildKit 状態を
  保持する方式もあるが、fork PR ジョブからも公開ディスクを読めるデフォルトポリシー
  等の注意点があり、初期導入では不要。

### その他の注意点

- Ubuntu バージョン: `latest` エイリアスが 24.04 → 26.04 へ移行中。
  現行 CI と揃えるなら `avrea-ubuntu-24.04-*` へのピン止めを検討する価値がある。
- 並行数上限は利用量に応じて段階的に上がる方式。Trivy の 24 並列ファンアウトは
  無料開始直後は絞られる可能性がある。
- `merge` ジョブは `DOCKERHUB_TOKEN` と `packages: write` を扱う。
  サードパーティランナーでシークレット実行することになる点は評価に含める
  （Avrea は SOC 2 / ISO 27001 認証を主張している）。
- actionlint を使う場合、Avrea ラベルを `.github/actionlint.yaml` に登録する必要がある
  （本リポジトリでは現状未使用）。

## コスト見積もり

直近 20 run 分の課金時間（build: amd64 172.6 分 / arm64 158.1 分、軽量分 13.7 分）から試算。

| 移行範囲 | 20 run あたり | 備考 |
|---|---|---|
| PR #238 の範囲のみ（軽量、2 vCPU x86） | 約 \$0.06 | Trivy 週次含めても月 \$1 未満。クレジット内 |
| 全 `build` を 4 vCPU/8 GB 化 | 約 \$3.89 | amd64 \$1.04 + arm64 \$2.85 |
| 全 `build` を 4 vCPU/16 GB 化 | 約 \$5.17 | amd64 \$1.38 + arm64 \$3.79 |

- 2026-12 は docker-build が 24 日間で 100 run 発火しており（Renovate の
  バージョン更新 PR が多い時期）、このペース（月約 125 run）では
  全移行で月 \$24〜32 となり、\$12 クレジットを超えて実費が発生する。
- 通常ペース（月 40〜60 run と仮定）でも月 \$8〜16 で、クレジットと実費が拮抗する。
- 対して GitHub 標準ランナーは公開リポジトリ無料のため、現行コストは \$0。
  **コスト最適化という観点では移行する理由がない。**

## `build` ジョブを移行する場合の具体形（参考）

PR #238 の形ではなく、`build` の条件式を書き換え、キャッシュへ `url_v2` を付ける必要がある。

```yaml
runs-on: ${{ matrix.platform == 'linux/amd64'
  && 'avrea-ubuntu-latest-4-vcpu'
  || 'avrea-ubuntu-latest-arm-4-vcpu' }}
# cache-from: type=gha,url_v2=https://cache.avrea.com/,scope=...
# cache-to:   type=gha,url_v2=https://cache.avrea.com/,mode=max,scope=...
```

期待効果（理論上限）: CPU 律速部分が x86 で約 3 割、ARM で最大約半分に短縮できれば、
dnsdist や pdnsrec のような 6〜8 分ジョブで 2〜3 分程度の短縮が見込める。
ただし apt / ソース取得・キャッシュ転送・push の通信部分は Amdahl の法則で
律速になるため、実際の短縮率はベンチマーク比より小さくなる。

## 所感・次のアクション

- PR #238 は「軽量ジョブのみ・2 vCPU・実績なし」の三点で導入メリットがほぼないため、
  このままのマージは推奨しない。クローズしてよい。
- もし時間短縮を目的に試すなら、`build` ジョブ限定・4 vCPU・`url_v2` 付きの
  別ブランチを用意し、重量イメージ（例: stork-server、pdnsrec、dnsdist）を
  `workflow_dispatch` で数回ずつ両ランナーで回して
  "Build and push by digest" ステップ時間を比較するのが最小の検証になる。
  初回は Avrea 側キャッシュが冷えているため、2 回目以降（warm）で比較すること。
- トライアルで ARM 4 vCPU の短縮が大きくても、月コストがクレジット超過する
  ペースでは継続判断が別途必要。無料クレジット（\$12/月）で賄える範囲に
  運用を絞る（例: 重量イメージのみ Avrea、他は GitHub）運用もあり得る。

## 情報源

- [PR #238: Run 2 GitHub Actions workflows on Avrea runners](https://github.com/kometchtech/docker-build/pull/238)
  - bot による変換内容と対象ジョブの確認
- [Avrea Docs - GitHub Actions Runners](https://docs.avrea.com/runners)
  - ラベル一覧（2/4/8 vCPU、ARM は Apple M5 Max）、ディスクサイズ、latest エイリアスの移行
- [Avrea Pricing](https://avrea.com/pricing)
  - x86 2 vCPU \$0.004/min〜、ARM 2 vCPU \$0.012/min〜、月 \$12 クレジット、秒単位課金
- [Avrea Docs - Docker cache](https://docs.avrea.com/cache/build-cache/docker)
  - `url_v2=https://cache.avrea.com/` 必須（なしでは ARM 失敗）、mode=max 推奨、persistent disk
- [Avrea vs GitHub-hosted runners](https://avrea.com/avrea-vs-github-hosted-runners)
  - 公開リポジトリの標準ランナーは無料であること、RunsOn ベンチマーク転載、キャッシュベンチ
- [GitHub Docs - Actions runner pricing](https://docs.github.com/en/billing/reference/actions-runner-pricing)
  - 標準ランナーと larger runner の料金体系
- [GitHub Changelog - ARM64 hosted runners for public repositories](https://blog.github.com/changelog/2025-08-07-arm64-hosted-runners-for-public-repositories-are-now-generally-available/)
  - 公開リポジトリ向け ARM64 標準ランナー（4 vCPU）の一般提供
- 本リポジトリの実行履歴（`gh api .../actions/runs/{id}/jobs`）で集計したジョブ時間
- `.github/workflows/docker-build.yml` / `trivy-scan.yml`、各 `Dockerfile` のビルド手順
