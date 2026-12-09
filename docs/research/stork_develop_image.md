# Stork 開発版（Development）コンテナイメージ リサーチレポート

> 調査日: 2026-12-10

## 概要

ISC Stork は現在 current stable（`2.6.1` の署名付きリリース tarball）でビルドしている。
ISC のダウンロードページには **`2.7.0` が "Development" として stable と並んで掲載**されており、
この tarball にも stable と同じ ISC の PGP 署名が付いている（検証成功）。
したがって開発版イメージは **GitLab を clone する必要なく、既存 `Dockerfile` の
`ARG VERSION` を差し替えるだけで作成できる**。
CI バリアントに `dev` を追加し、`VERSION.dev` を `2.7.0-dev` とすれば、
タグは `2.7.0-dev`（固定）と `dev`（移動）になる。

## 詳細

### 現状（current stable）のビルドとタグ

- `stork-server/` と `stork-agent/` の `VERSION` はともに `2.6.1`。
- `Dockerfile` は `ARG VERSION` を tarball URL に使い、ISC の keyblock で detached PGP 署名を検証してから
  `rake build:server_dist` / `rake build:agent_dist` を実行する。
- CI（`.github/workflows/docker-build.yml`）のバリアントは `stable` / `alpha` / `beta`。
  - バージョンタグ: `VERSION` ファイルの値（例 `2.6.1`）
  - チャンネルタグ: stable は `latest`、それ以外はバリアント名（`alpha` / `beta`）
  - GHCR と Docker Hub に同じマルチアーチmanifestを公開。
  - ビルドは `target` × `platform` の matrix で並列実行され、キャッシュスコープと
    ダイジェスト成果物名にバリアント名が入るため、同じ image の別バリアントも衝突しない。

### ISC の Development リリース（当初の提案を修正する重要な点）

ISC の [ダウンロードページ Stork セクション](https://www.isc.org/download/#Stork) の掲載内容:

| Version | Status | Release | EOL | パッケージ |
|---|---|---|---|---|
| 2.4.3 | Current Stable（旧 2.4 ブランチ） | Dec 2026 | Q4 2026 | `stork` |
| 2.6.1 | Current Stable | Dec 2026 | Q2 2027 | `stork` |
| **2.7.0** | **Development** | Dec 2026 | Q1 2027 | `stork-dev` |

- `https://downloads.isc.org/isc/stork/2.7.0/` に `stork-2.7.0.tar.gz`、
  `stork-2.7.0.tar.gz.asc`、`Stork-2.7.0-ReleaseNotes.txt` が存在する。
- 実際にダウンロードして ISC の keyblock で検証した結果:
  `Good signature from "Wlodek Wencel (Code-Signing Key) <wlodek@isc.org>"`、
  key fingerprint `0259 A33B 5F5A 3A44 66CF 345C 7A5E 084C ACA5 1884`（2026-12-10 確認）。
- tarball 内の `backend/version.go` は `Version = "2.7.0"`。
- リリースノート冒頭は "Welcome to Stork 2.7.0, **the first development release in the 2.7 series**"。
- つまり stable と同じ「署名付き公式 tarball」の経路で開発版も取得でき、
  再現性・署名検証・ビルド手順を完全に共通化できる。

### upstream リポジトリの状況（参考情報）

- ISC の作業リポジトリは GitLab `https://gitlab.isc.org/isc-projects/stork`（Project ID 87）。
  GitHub `isc-projects/stork` は「mirror of the working repository」であり、ブランチは
  `master` と `stork_v2_0` のみ。**`develop` ブランチは存在しない**。
- GitLab `master` の HEAD は `aeb2f87650273b3264161d6867fd6b8cf6b5ebe9`、
  `backend/version.go` の `Version` は `2.7.0`。GitHub ミラーの `master` は
  `c61c5f4526f49299e5b76784c4bd946c540c0b10` / `2.6.0` で遅れている。
- 当初は「GitLab master をコミット固定して clone する」案を検討し PoC も成功したが、
  上記のとおり署名付き Development tarball があるため、イメージビルドには不要となった。

### リリース tarball と git ツリーの差

- `stork-2.6.1.tar.gz` のファイル一覧 1608 件と、GitHub ミラー master の blob 1607 件を比較すると、
  差分は `webui/src/app/auth-interceptor.spec.ts`（tarball のみ）と
  `webui/.browserlistrc`（master のみ）の 2 件だけ。
- リリース tarball はほぼ git ツリーそのもので、ビルドに必要な生成物は含まれていない。
- 現行 Dockerfile は `rake prepare` を明示的に実行していないが、Rake のファイルタスクが
  `npm ci`（`webui/node_modules`）、Sphinx venv、protoc / Go ツールなどを必要時に自動導入する。
  GitLab チェックアウトからの PoC でも `rake prepare` なしでビルド成功を確認済み。

### 推奨するタグ設計

| 項目 | stable | dev |
|---|---|---|
| バージョンファイル | `VERSION` = `2.6.1` | `VERSION.dev` = `2.7.0-dev` |
| ソース | ISC リリース tarball `2.6.1`（PGP 検証） | ISC Development tarball `2.7.0`（PGP 検証） |
| バージョンタグ | `2.6.1` | `2.7.0-dev` |
| チャンネルタグ | `latest` | `dev`（最新開発版を指す移動タグ） |

- `VERSION.dev` に `2.7.0-dev` を入れれば、既存の CI タグ生成ロジック
  （`release_version` と `CHANNEL_TAG`）を**変更せずに** `2.7.0-dev` タグが作れる。
- `Dockerfile.dev` は既存 `Dockerfile` のコピーにのみ、tarball URL 用の
  `SRC_VERSION="${VERSION%-dev}"` を 1 行足すだけでよい（OCI ラベルは `2.7.0-dev` のまま）。
  PGP 検証ロジックはそのまま使う。
- 別案: `VERSION.dev` = `2.7.0` として CI 側で `-dev` を付ける方法もあるが、
  タグ生成ロジック（4 箇所）の改修が必要で差分が大きい。

### 実装時に必要な変更点（見込み）

1. `.gitignore`: `Dockerfile.*` が無視されているため `!Dockerfile.dev` を追加。
2. `stork-server/Dockerfile.dev` / `stork-agent/Dockerfile.dev` を新規作成。
   既存 `Dockerfile` をコピーし、`ARG VERSION=2.7.0-dev` と
   tarball URL の `${VERSION}` を `${VERSION%-dev}` に置き換える（PGP 検証は維持）。
3. `stork-server/VERSION.dev` / `stork-agent/VERSION.dev` に `2.7.0-dev` を配置。
4. `.github/scripts/select-build-targets.py`:
   - `workflow_dispatch` の許可バリアントに `dev` を追加（22 行目付近）。
   - 変更ファイル判定に `('dev', {'Dockerfile.dev', 'VERSION.dev'}, 'Dockerfile.dev')` を追加（36〜42 行目付近）。`entrypoint.sh` は入れず、stable 変更時に dev が選ばれないようにする。
5. `.github/workflows/docker-build.yml`:
   - `push` / `pull_request` の `paths` に `**/Dockerfile.dev` と `**/VERSION.dev` を追加。
   - `workflow_dispatch` の `variant` choice に `dev` を追加。
   - 「Check for newer changes」で比較するファイルリストに `Dockerfile.dev` / `VERSION.dev` を追加。
   - タグ生成ロジック自体は変更不要（`VERSION.dev` = `2.7.0-dev` を想定）。
6. `README.md` / 各 README: バリアント説明に `dev` を追加。
   README の「stork-agent / stork-server は untracked で CI 対象外」という記述は現在の実態と
   異なるため併せて修正候補。
7. Renovate: ベースイメージ digest は既存の dockerfile manager で更新される。
   `VERSION.dev` の Development バージョン（例 `2.7.0` → `2.7.1`）の追従は
   custom regex manager または手動 PR を検討。

### 運用上の論点

- **ビルド trigger（分離する）**: dev は stable のビルドに同行させない。
  `select-build-targets.py` は変更ファイル名で variant を選ぶため、
  dev の `relevant` を `{'Dockerfile.dev', 'VERSION.dev'}` のみとすれば、
  stable 側（`Dockerfile` / `VERSION`）の変更では dev ターゲットは選ばれない。
  `workflow_dispatch` も `variant` を 1 つしか受け取らないので単独ビルドになる。
  さらに同一 ref の run は `concurrency.group: docker-build-${{ github.ref }}` で
  キューされるため、別途トリガーした stable / dev も同時実行されない。
  - 例外: 同一コミットで stable と dev のファイルを両方変更した場合は
    1 つの run の matrix に両ターゲットが入り並列になる。完全に避けたい場合は
    dev 専用 workflow を分け、同じ `concurrency.group` を付ける方法がある
    （workflow 複製が必要でコスト高）。通常はタグが異なるため問題にならない。
- **開発版の更新**: ISC が新しい Development リリースを出したタイミングで
  `VERSION.dev` と `Dockerfile.dev` の `ARG VERSION` デフォルト値を bump する。
- **不安定性**: Development リリースは stable より変更が入り得るが、公式署名付き tarball
  を使うので署名検証は stable と同じく維持できる。ビルド失敗時は `fail-fast: false` により
  stable 成果物には影響しない。
- **`dev` タグ**: 移動タグなので、利用側は必要なら `2.7.0-dev` のような固定タグを使う。
  将来 stable `2.7.0` が出ても `2.7.0-dev` と衝突しない。

### 判断材料: 未決定の2点

#### 1. 新しい Development リリースへの `VERSION.dev` bump（手動 PR / Renovate）

**事実**

- `renovate.json` の `enabledManagers` は `github-actions` と `dockerfile` のみで、`VERSION` 系ファイルは対象外。
  既存のバージョン更新（stork 2.6.1 は PR #231、knot 3.6.3 は #230 など）はすべて手動 PR。
- ISC 配布一覧での 2026 年のリリース間隔は 2.4.0(2/25) → 2.5.0(6/3) → 2.5.1(8/12) →
  2.6.0(10/14) → 2.6.1(12/9) → 2.7.0(12/9) で、およそ 1〜2 か月ごと。bump 頻度は低い。
- GitHub ミラーのタグは `v2.6.0` 止まりで、`github-releases` datasource では `2.6.1` / `2.7.0` を検出できない。
  ISC GitLab の API は無認証では 403 だった。
- Renovate の `custom.regex` + custom datasource（`format: "html"`）なら
  `https://downloads.isc.org/isc/stork/` のディレクトリ一覧から最新版を検出できる
  （公式ドキュメントに HTML page の例がある）。ただし `enabledManagers` への `custom.regex` 追加、
  `managerFilePatterns` / `matchStrings` / `extractVersion`、`-dev` を付ける
  `autoReplaceStringTemplate`、`Dockerfile.dev` の `ARG` デフォルトをどう扱うか、などの設定と検証が必要。

| 方式 | メリット | デメリット |
|---|---|---|
| 手動 PR | 既存運用と一貫。レビューで署名・Release Notes を確認できる。設定不要 | 更新忘れのリスク。1〜2 か月ごとの手作業 |
| Renovate custom manager | 更新漏れを自動防止。Dependency Dashboard に集約 | 設定が複雑（HTML スクレイピング + `-dev` サフィックス + 2ファイル）。ISC GitLab/GitHub のタグが使えず独自 datasource が必要。動作確認に時間 |

**決定**: **手動 PR** で対応する。頻度が低く、stable の bump も手動なので運用が一貫する。
`VERSION.dev` と `Dockerfile.dev` の `ARG VERSION` デフォルトを更新し、署名と Release Notes を
確認して PR でレビューする。更新漏れが実際に問題になった段階で
`custom.regex` + custom datasource(html) を検討する。

#### 2. 開発版ビルド失敗時の扱い（失敗扱い / `continue-on-error`）

**事実**

- `build` job は `strategy.fail-fast: false`。1 レッグが失敗しても他プラットフォーム/ターゲットは続行する。
- `merge` job は `needs: [prepare, build]` なので、**1 つでも build が失敗するとその run の全 target で
  merge がスキップ**される。stable と dev が同じ run に居る場合は dev 失敗が stable 公開も止める
  （trigger 分離済みなので通常は別 run）。
- PR では `push: ${{ github.event_name != 'pull_request' }}` なので公開は行われず、
  失敗は PR のチェックとして表示されるだけ。
- `continue-on-error` を build job に付けても、下流 merge は「成功」として走るが、
  失敗したアーキの digest 成果物が無いため merge が `digest file not found` で失敗する。
  つまり**失敗を隠すだけで、安全に無視することはできない**（merge もスキップする条件追加が必要）。

| 方式 | メリット | デメリット |
|---|---|---|
| 失敗扱いのまま | 開発版の壊れを早期検知。merge が不正な manifest を作らない | PR チェックが赤くなる。同一 run なら stable 公開も止まる |
| `continue-on-error` | PR を緑にできる | 失敗を隠すだけ。merge が別の形で失敗する／成果物欠落リスク。dev の早期検知意味が薄れる |

**決定**: `continue-on-error` は使わず**失敗扱いのまま**にする。dev イメージの目的は開発版の問題を
早く拾うことなので、赤いチェックは価値がある。ノイズが問題なら dev 専用 workflow に分けて
ステータスを独立させ、ブランチ保護の必須チェックには入れない（上の trigger 分離と同じ選択肢）。

## 情報源

- [ISC Downloads – Stork](https://www.isc.org/download/#Stork) - `2.7.0` が Development として掲載
- [ISC Stork 2.7.0 配布ディレクトリ](https://downloads.isc.org/isc/stork/2.7.0/) - tarball / PGP signature / Release Notes
- [Stork 2.7.0 Release Notes](https://downloads.isc.org/isc/stork/2.7.0/Stork-2.7.0-ReleaseNotes.txt) - "first development release in the 2.7 series"
- [ISC GitLab の stork プロジェクト](https://gitlab.isc.org/isc-projects/stork) - 上游の作業リポジトリ
- [GitLab master の backend/version.go](https://gitlab.isc.org/isc-projects/stork/-/raw/master/backend/version.go) - `2.7.0`
- [GitHub ミラー isc-projects/stork](https://github.com/isc-projects/stork) - `develop` ブランチなし、master は `2.6.0`
- [上游 docker/images/stork.Dockerfile](https://github.com/isc-projects/stork/blob/master/docker/images/stork.Dockerfile) - ソースからのビルド手順
- [ISC ソース入手方法 (KB)](https://kb.isc.org/docs/aa-01037) - リポジトリとリリースタグの説明

## 所感・次のアクション

- **提案を修正**: 当初は GitLab master のコミット固定 clone を推奨していたが、
  ISC が署名付き Development tarball を公開していることが判明し、
  「stable と同じ Dockerfile ロジックを再利用する」案に変更した。差分が圧倒的に小さい。
- タグは `VERSION.dev` = `2.7.0-dev` にすれば CI のタグ生成ロジックをほぼ触らずに実現できる。
- PoC 1（GitLab master コミット固定 clone）: **成功**。`EXIT=0`・約 189 秒、
  `stork-server --version` は `2.7.0`、イメージ 182 MB。`rake prepare` なしで
  npm ci / Sphinx / protoc / Go ツールの自動導入が機能した。
- PoC 2（既存 `Dockerfile` に `VERSION=2.7.0` を渡す signed tarball ビルド）: **成功**。
  2026-12-10 に `docker build --build-arg VERSION=2.7.0 -f stork-server/Dockerfile`
  を実行し、`EXIT=0`・約 177 秒で `stork-signed-dev-poc:2.7.0` を作成。
  ビルドログ上で `gpg: Good signature from "Wlodek Wencel (Code-Signing Key)"` を確認し、
  コンテナ内で `stork-server --version` は `2.7.0` を返した（イメージサイズ 206 MB）。
  既存 Dockerfile を**一切変更せず** `ARG VERSION` の差し替えだけで Development 版が
  ビルドできることを実証した。未検証点: arm64、CI 組み込み、ランタイム動作確認。
- trigger は **stable と分離**（dev ファイル変更時または手動 dispatch のみ）に決定。
  「stable 変更時に dev も同時ビルド」は採用しない。
- 決定: `VERSION.dev` の bump は手動 PR、開発版ビルド失敗は失敗扱いのまま
  （`continue-on-error` 不使用）。dev 専用 workflow への分離は必要になったら再検討。
