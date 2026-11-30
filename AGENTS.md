# AGENTS.md — Ns Shift Optimizer API

このファイルはリポジトリ全体に適用する、AI支援開発向けの作業ガイドです。既存コード、テスト、設定、`README.md`、`.github/CONTRIBUTING.md`、CI、Issue・PRテンプレートを正として扱い、矛盾や不明点は推測で確定せず人間へ確認してください。

## 1. プロジェクト概要

Ns Shift Optimizer APIは、Ns ShiftからJSONで生成条件を受け取り、OR-Toolsでシフトを最適化してJSONを返すFastAPIサービスです。DjangoやNs ShiftのDBへ直接接続しない、ステートレスなAPI境界を維持します。

## 2. 技術スタック

- Python 3.12、FastAPI、Pydantic、Uvicorn
- Google OR-Tools CP-SAT
- Docker、Docker Compose
- Google Cloud Run設定（`service.yaml`）
- Pytest、Ruff、GitHub Actions

依存関係の正本は`requirements.txt`です。

## 3. ディレクトリ構成と責務

- `app/main.py`: HTTP入口、認証依存、入力受付、レスポンス化
- `app/auth.py`: APIキー認証
- `app/schemas.py`: Ns Shiftと送受信するPydanticモデル
- `app/context.py`: リクエストの整合性検証と最適化コンテキスト構築
- `app/types.py`: Django非依存の内部型・ドメインデータ
- `app/constants.py`: 勤務区分などAPIとSolverで共有する定数
- `app/optimization.py`: ハード制約、目的関数、優先順位付き最適化フェーズ
- `app/results.py`: Solver内部結果のJSON安全なレスポンス・issueへの変換
- `app/runtime_metrics.py`: CPU時間、経過時間、ピークメモリ、実行設定の計測
- `tests/`: API、入力検証、制約、最適化、metricsの回帰テスト

HTTP、入力変換、最適化、結果変換の責務を混在させないでください。

## 4. 開発時に参照するファイル

- `README.md`: API構成、ローカル起動、API応答、Cloud Run設定
- `.github/CONTRIBUTING.md`: GitHub運用と命名規則
- `.github/workflows/ci.yml`: CIの検証手順
- `.github/ISSUE_TEMPLATE/`, `.github/pull_request_template.md`: Issue・PRの書式
- `compose.yml`, `Dockerfile`, `.env.example`: ローカル・コンテナ環境
- `service.yaml`: Cloud RunのCPU、メモリ、並行数、タイムアウト、環境変数
- `app/schemas.py`, `app/constants.py`: Ns ShiftとのAPI契約
- `app/optimization.py`, `app/results.py`: 制約、評価、Solver状態、応答変換
- `tests/`: 現在保証されている挙動

## 5. ローカル開発環境

`.env.example`をコピーし、Ns Shift側と同じAPIキーをローカル`.env`へ設定します。秘密情報はコミットしません。

```bash
cp .env.example .env
docker compose up --build
```

ヘルスチェックは`http://localhost:8080/health`、Swagger UIは`http://localhost:8080/docs`です。Composeは`app/`をマウントし、Uvicornを`--reload`付きの1プロセスで起動します。

CPU、worker数、seedを変える場合は`.env`を更新し、コンテナを再作成します。

```bash
docker compose up -d --force-recreate
```

## 6. テスト・品質チェック

CIの基本コマンドは以下です。

```bash
ruff check .
python -m pytest -p no:cacheprovider tests
```

Dockerイメージ内で確認する場合はREADMEの手順を使います。

```bash
docker build -t ns-shift-optimizer-api .
docker run --rm -v "$(pwd)/tests:/app/tests:ro" ns-shift-optimizer-api python -m pytest -p no:cacheprovider tests
```

最適化ロジック変更時は、関連する制約テストに加えて同一条件の性能・Solver状態・フェーズ結果を確認してください。

## 7. Issue・ブランチ・コミット・PR

- 作業前に既存Issue・PRを検索し、原則として1 Issue・1ブランチ・1 PRで進める
- Issueタイトルは`[Feature]`または`[Bug]`、本文は既存テンプレートを使う
- ブランチは`.github/CONTRIBUTING.md`の`type/description`形式を使う。必要に応じてIssue番号を含める
- コミットとPRタイトルはConventional Commits形式にする
- PR本文はテンプレートを使い、`Closes #番号`、変更内容、テスト結果、API・性能への影響を記載する
- CI成功を確認し、マージは人間へ依頼する

## 8. コーディング規約

- Python 3.12と`pyproject.toml`のRuff設定に従う
- HTTPモデルとSolver内部型を分離し、SolverオブジェクトをAPIへ露出しない
- Pydanticと`context.py`で不正入力を検証し、エラー形式を維持する
- APIや内部計測はステートレスに保ち、リクエスト間で結果を共有しない
- 設定値は既存の環境変数・Compose・`service.yaml`から取得する
- 変更は必要最小限とし、無関係な整形やリファクタリングを混ぜない

## 9. 禁止事項

- ハード制約、目的関数、最適化フェーズの順序・優先順位を無断で変更すること
- `FEASIBLE`を`OPTIMAL`として扱うこと
- 評価基準、期待値、テスト、ベンチマークを変更して結果を通すこと
- APIの必須フィールド削除や意味変更など、後方互換性を壊すこと
- CPU、worker数、seed、タイムアウトを根拠なく変更すること
- テストの削除・弱体化で検証を通すこと
- 秘密情報を出力・コミットすること
- `git reset --hard`、強制push、無断マージを行うこと
- 本番環境へ無断でアクセス・デプロイすること

## 10. タスクの完了条件

- Issueの目的を満たし、無関係な変更がない
- Ruffと全Pytestが成功している
- API契約、制約、Solver状態、性能、実行設定への影響を確認している
- 最適化変更では制約テストと同条件の性能評価結果を記録している
- ドキュメントと実装が矛盾していない
- CIが成功し、人間がレビューできる状態になっている

## 11. 人間の承認が必要な操作

- APIスキーマ、認証、エラー形式、勤務区分の変更
- ハード制約、目的関数、最適化フェーズ、評価基準の変更
- CPU、worker数、seed、タイムアウト、Cloud Run設定の変更
- 大規模な依存関係更新、アーキテクチャ変更、既存機能の削除
- 本番デプロイ、本番環境変数・IAMの変更、本番ログへのアクセス
- PRのマージ、履歴を書き換えるGit操作

## 12. 他リポジトリとの連携

Ns Shiftとの契約は本リポジトリの`app/schemas.py`・`app/constants.py`と、Ns Shift側の`shifts/shift_generation/`を対応させて確認します。リクエスト必須項目、勤務区分、認証、HTTP status、エラー、`solver_status`、`issues`、`phase_results`、`metrics`の後方互換性を維持してください。

API契約を変更する場合はNs Shift側の受信・保存・表示まで確認します。optimizer_benchmarkで性能を比較する場合はdataset、seed、CPU、worker数、タイムアウト、評価器の条件を揃え、実測値と推測値を分け、`FEASIBLE`と`OPTIMAL`を別に報告してください。
