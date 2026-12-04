# Ns Shift Optimizer API

Ns Shift のシフト自動生成処理を、Django本体から分離して実行するためのFastAPIサービスです。

Google Cloud Run上でOR-Toolsを実行し、Render上のNs ShiftからHTTP経由でシフト生成を依頼する構成を想定しています。リポジトリにはCloud Run用設定がありますが、実環境へのデプロイ状況はリポジトリだけでは確定できません。

## Architecture

```text
Render
┌──────────────────────────┐
│ Ns Shift                 │
│ Django                   │
│                          │
│ DBから生成条件を取得        │
│ ↓                        │
│ API用JSONを作成           │
└────────────┬─────────────┘
             │
             │ HTTP / JSON
             ▼
Cloud Run
┌──────────────────────────┐
│ Ns Shift Optimizer API   │
│ FastAPI + OR-Tools       │
│                          │
│ JSONを受信                │
│ ↓                        │
│ シフト最適化               │
│ ↓                        │
│ 結果をJSONで返却           │
└────────────┬─────────────┘
             │
             ▼
         Ns Shift
             │
             ▼
        DjangoがDBへ保存
```

このAPIはDjangoやNs Shiftのデータベースへ直接接続しません。

スタッフ情報、勤務条件、固定勤務、前月からの連勤数など、シフト生成に必要な情報はNs Shift側でJSONへ変換して送信します。

## Current Status

現在は、Django非依存のOR-Tools最適化器をHTTP APIから実行し、生成結果をJSONで返却できます。

実装済み：

* DockerによるFastAPI実行環境
* `GET /health`
* `POST /generate`
* PydanticによるNs Shift payloadのvalidation
* `GenerateShiftRequest` から `OptimizationContext` への変換
* OR-Toolsによる内部シフト最適化
* `/generate` からOR-Tools最適化を実行
* 生成結果・最適化フェーズ結果のJSON返却
* 入力payloadのフィールド間整合性検証
* APIテスト
* Cloud Run用の`service.yaml`と`PORT`環境変数に対応したコンテナ起動設定

`/generate` はpayloadを検証した後にOR-Toolsを実行し、全スタッフ・全対象日について1件ずつ勤務結果を返します。固定の希望休・有給・特別休・研修もレスポンスに含まれます。

## Project Structure

```text
.
├── app/
│   ├── __init__.py
│   ├── constants.py
│   ├── context.py
│   ├── main.py
│   ├── optimization.py
│   ├── results.py
│   ├── schemas.py
│   └── types.py
├── tests/
│   ├── test_context_and_optimization.py
│   └── test_main.py
├── Dockerfile
├── compose.yml
├── .env.example
├── requirements.txt
├── service.yaml
├── .dockerignore
├── .gitignore
└── README.md
```

### `app/main.py`

FastAPIのエントリーポイントです。

`/health` や `/generate` などのAPIエンドポイントを定義します。

### `app/schemas.py`

Ns Shiftから受信するJSONと、APIが返すJSONのPydanticモデルを定義します。

### `app/results.py`

OR-Toolsのsolver・変数・tuple keyを含む内部結果を、JSON安全なレスポンスモデルへ変換します。

### `app/types.py`

能力レベルや曜日など、複数のschemaから利用する共通型を定義します。

### `tests/`

APIの正常系・validation errorなどをテストします。

## Local Development

ローカルでNs Shiftと連携する場合は、以下を実行します。

```bash
test -e .env || cp .env.example .env
# Ns Shift側の .env に設定する OPTIMIZER_API_KEY と同じ値を .env に設定する
docker compose up -d --build
docker compose ps
```

`http://localhost:8080/health` でヘルスチェック、`http://localhost:8080/docs` でSwagger UIを開けます。

Composeでは既定でAPIコンテナを2 CPUに制限し、`ORTOOLS_NUM_SEARCH_WORKERS=2`、`ORTOOLS_RANDOM_SEED=1` をOR-Toolsへ渡します。`.env` の次の値を変更してコンテナを再作成すると、CPU上限とworker数を指定できます。

```dotenv
OPTIMIZER_CPU_LIMIT=1.0
ORTOOLS_NUM_SEARCH_WORKERS=1
ORTOOLS_RANDOM_SEED=1
```

```bash
docker compose up -d --force-recreate
```

CPU上限はコンテナ単位、worker数はAPIプロセス単位の設定です。`POST /generate` のリクエストごとに変更はできません。Cloud Runでは `service.yaml` のCPU limitと各環境変数を同じ値にしてデプロイします。

Uvicornは1プロセスで動作し、`app/` をマウントして `--reload` で起動するため、Pythonコードの保存後はイメージを再buildせず自動再起動します。`requirements.txt` またはDockerfileを変更した場合だけ `docker compose up -d --build` を実行してください。

開発時の接続経路は以下です。

```text
Ns Shift (DEBUG=true) -> http://host.docker.internal:8080 -> local Optimizer API
Ns Shift (DEBUG=false) -> OPTIMIZER_API_URL -> Cloud Run Optimizer API
```

停止時は次を実行します。このリポジトリはDBを持ちませんが、他のCompose環境でもvolume削除を伴う`down -v`は必要性を確認せず使用しないでください。

```bash
docker compose down
```

### トラブルシューティング

- 起動状態: `docker compose ps`
- ログ: `docker compose logs api`
- ヘルスチェック: `curl http://localhost:8080/health`
- Ns Shiftから接続できない場合: 両方の`OPTIMIZER_API_KEY`、Ns Shift側の`LOCAL_OPTIMIZER_API_URL`、ポート`8080`の競合を確認
- 設定変更が反映されない場合: `docker compose up -d --force-recreate`
- 依存関係変更後の不具合: `docker compose up -d --build`

## Run with Docker

Docker imageをビルドします。

```bash
docker build -t ns-shift-optimizer-api .
```

コンテナを起動します。

```bash
docker run --rm -p 8080:8080 ns-shift-optimizer-api
```

起動後、以下へアクセスできます。

```text
Health Check
http://localhost:8080/health

Swagger UI
http://localhost:8080/docs
```

`/health` が以下を返せばAPIは正常に起動しています。

```json
{
  "status": "ok"
}
```

## POST /generate

Ns Shiftのシフト生成用payloadを受け取り、最適化済みのシフトを返すエンドポイントです。

正常なpayloadを送信すると、例えば以下を返します。

```json
{
  "status": "success",
  "solver_status": "OPTIMAL",
  "shifts": [
    {
      "staff_id": 1,
      "date": "2026-09-01",
      "shift_type": "day"
    }
  ],
  "phase_results": [
    {
      "name": "night_count_balance",
      "status": "OPTIMAL",
      "objective_value": 0,
      "optimal": true,
      "time_limit_seconds": 40.0,
      "wall_time_seconds": 0.7,
      "best_objective_bound": 0.0,
      "branches": 6200,
      "conflicts": 1,
      "solution_found": true
    }
  ],
  "metrics": {
    "internal_elapsed_seconds": 87.2,
    "context_build_seconds": 0.001,
    "model_build_seconds": 0.072,
    "result_build_seconds": 0.005,
    "cpu_time_seconds": 173.5,
    "cpu_percent": 198.9,
    "peak_memory_mb": 188.1,
    "logical_cpu_count": 8,
    "cpu_limit": 2.0,
    "ortools_version": "9.15.6755",
    "num_search_workers": 2,
    "solver_seed": 1
  }
}
```

`metrics`は既存クライアントとの互換性を保つ追加フィールドです。フェーズ時間とAPI内部時間は単調時計で計測します。CPU使用率は複数CPUを使用すると100%を超え、ピークメモリはAPIプロセス生存期間の最大RSSを示します。

入力内のスタッフID・対象日・日別ルール・休日数が整合しない場合や、固定条件が成立しない場合は、HTTP 422と日本語の説明を返します。

## Cloud Run Configuration

Cloud Run用の設定は [service.yaml](service.yaml) でGit管理します。デプロイ前に、`IMAGE_URL` を実際のコンテナイメージURLへ置き換えてください。Project ID、リージョン、Artifact Registry、IAM、公開可否、Service Accountは、このファイルでは固定しておらず、実デプロイ時に決定します。

| 設定 | 値 | 目的 |
| --- | --- | --- |
| CPU | 2 vCPU | OR-Toolsの最適化を2 vCPUで実行するため。 |
| Memory | 2 GiB | 最適化モデルとsolverが必要とするメモリを確保するため。 |
| Concurrency | 1 | 同一インスタンスで重い生成処理を複数同時実行しないため。 |
| Min instances | 0 | 未使用時にscale-to-zeroしてコストを抑えるため。 |
| Max instances | 2 | 最大2件まで並列生成可能にしつつ、想定外のスケールアウトを抑えるため。 |
| Timeout | 300秒 | シフト生成に最大300秒を許可するため。 |
| Startup CPU Boost | ON | scale-to-zero後のコールドスタート時間を短縮するため。 |
| OR-Tools workers | 2 | 割り当てCPU数とOR-Tools worker数を揃えるため。 |
| Billing | request-based | リクエスト処理中を中心にCPUを割り当てるため。 |

DockerfileはCloud Runの`PORT`環境変数を優先し、未設定時は`8080`で`0.0.0.0`に待ち受けます。

## Optimization Policy

ハード制約、目的関数、フェーズ順序、Solver状態、実行条件、ベンチマーク評価は[`docs/optimization-policy.md`](docs/optimization-policy.md)を参照してください。

## Verify

Dockerを使い、Ruffと全PytestをCI相当の条件でまとめて実行します。

```bash
./scripts/verify.sh
```

## Lint

Ruffでコードを確認します。

```bash
ruff check .
```

## Run Tests

Docker imageをビルドします。

```bash
docker build -t ns-shift-optimizer-api .
```

ローカルの `tests` ディレクトリをコンテナへマウントしてテストします。

```bash
docker run --rm \
  -v "$(pwd)/tests:/app/tests:ro" \
  ns-shift-optimizer-api \
  python -m pytest -p no:cacheprovider tests
```

