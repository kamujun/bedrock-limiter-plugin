# Claude Code Bedrock コスト制限プラグイン

Claude Code を Amazon Bedrock 経由で使用するときの**日次・月次コスト制限**プラグインです。

設定した上限を超えるとプロンプトの処理をブロックし、指定した割合に達した段階で警告を表示します。

```
● UserPromptSubmit operation blocked by hook:                                                  
  [${CLAUDE_PLUGIN_ROOT}/hooks/bedrock_limiter.sh]: ⛔ 日次コスト上限超過:             
  $3.9745 / $3.00                                                                              
     上限を上げるには以下のファイルの daily_limit_usd を編集してください:
     /path/to/config.json
   
  Original prompt: こんにちは
```

## 前提条件

- バイナリは同梱のため追加インストール不要
- **Windows の場合は [Git for Windows](https://gitforwindows.org/)（Git Bash）のインストールが必須です。** hook は `bedrock_limiter.sh` を Git Bash 上で実行し、その中で OS を判別して Windows 用バイナリを起動します。Git for Windows が未インストールだと Claude Code が PowerShell にフォールバックし、`.sh` を実行できず hook が失敗します
    - Claude Code が bash を自動検出するため、起動元のターミナル（cmd / PowerShell / Git Bash のいずれ）は問いません。**Git for Windows がインストールされていること**が条件です
    - bash が自動検出されない場合は `settings.json` の環境変数 `CLAUDE_CODE_GIT_BASH_PATH` に bash.exe のパスを指定してください

対応プラットフォーム: Linux (amd64/arm64)、macOS (amd64/arm64)、Windows (amd64 / Git for Windows 必須)

## インストール

```
/plugin marketplace add https://github.com/eskyzr/claudecode-plugins.git
/plugin install bedrock-limiter@eskyzr
```

## セットアップ

インストール後、`/cost-status` を実行して動作確認してください。

料金データは初回プロンプト送信時に自動取得され、以後は約7日ごとに自動更新されます。手動操作は不要です。
（取得に失敗した場合は概算値で計算し、その旨を通知します。オンラインに復帰すれば自動で再取得します。）

## 設定

プラグインルート直下の `config.json` を編集します。初回プロンプト送信時にデフォルト値で自動生成されます。

```json
{
  "daily_limit_usd": 5.0,
  "monthly_limit_usd": 50.0,
  "warn_percent": 80,
  "bedrock_only": true
}
```

| 項目 | 説明 |
|---|---|
| `daily_limit_usd` | 1日あたりの上限（USD） |
| `monthly_limit_usd` | 1ヶ月あたりの上限（USD） |
| `warn_percent` | この割合を超えると警告を表示（デフォルト: 80%） |
| `bedrock_only` | `true`: Bedrock のみ集計 / `false`: 全プロバイダ集計 |

## 使用量確認

```bash
PLUGIN_ROOT=~/.claude/plugins/cache/eskyzr/bedrock-limiter/0.4.0

# コマンドラインから確認
"$PLUGIN_ROOT/hooks/bedrock_limiter.sh" --status

# 料金キャッシュを手動更新（通常は不要。自動更新されます）
"$PLUGIN_ROOT/hooks/bedrock_limiter.sh" --update-pricing
```
Windows では Git Bash から実行してください。


出力例:
```
集計対象: Bedrock のみ  |  料金データ: LiteLLM キャッシュ
今日の使用コスト:  $0.9982 / $5.00 (20.0%)  [███░░░░░░░░░░░░░░░░░]
今月の使用コスト:  $0.9982 / $50.00 (2.0%) [░░░░░░░░░░░░░░░░░░░░]
```

## 注意事項

- Claude Code 経由の Bedrock 呼び出しのみ追跡します（SDK 直接呼び出しは対象外）
- サブエージェント（Task ツール）が消費したトークンも集計対象に含みます
- transcript JSONL のタイムスタンプは UTC です
- 表示コストはあくまで目安です。実際の請求額は [AWS Cost Explorer](https://aws.amazon.com/aws-cost-management/aws-cost-explorer/) で確認してください
- 料金データの最新値は [AWS Bedrock 料金ページ](https://aws.amazon.com/bedrock/pricing/) を参照してください

## devcontainer での利用

devcontainer 内で Claude Code を動かす場合、transcript がコンテナ内に書かれるためホスト側からは見えません。
`devcontainer.json` に以下を追加してホストの `~/.claude/` をマウントしてください。

```json
"mounts": [
  "source=${localEnv:HOME}/.claude,target=/home/devcontainer/.claude,type=bind"
]
```

## バイナリのビルド（開発者向け）

`go/` ディレクトリ配下に Go ソースと Makefile があります。

### 前提条件

- Go 1.21 以上

```bash
# Ubuntu / Debian
sudo apt-get install -y golang-go

# または公式バイナリ
curl -fsSL https://go.dev/dl/go1.26.2.linux-amd64.tar.gz | sudo tar -C /usr/local -xz
export PATH=$PATH:/usr/local/go/bin
```

### ビルド

```bash
cd go
make build
```

全プラットフォーム向けにクロスコンパイルされ `go/bin/` に出力されます。

| バイナリ | 対象 |
|---|---|
| `bedrock-limiter-linux-amd64` | Linux x86_64 |
| `bedrock-limiter-linux-arm64` | Linux ARM64 |
| `bedrock-limiter-darwin-amd64` | macOS Intel |
| `bedrock-limiter-darwin-arm64` | macOS Apple Silicon |
| `bedrock-limiter-windows-amd64.exe` | Windows x64 |

ビルド後はバイナリをコミットしてプッシュしてください。

```bash
git add go/bin/
git commit -m "Update binaries"
git push
```

## 仕組みの話

`UserPromptSubmit` hook が毎プロンプト送信前に発火します。

料金データは[LiteLLM](https://github.com/BerriAI/litellm/blob/main/model_prices_and_context_window.json)を見ています。
ClaudeCodeは.claude配下に利用しているモデル名、トークン数などのデータを保管しており、このモデル名と料金データを突合して料金を計算しています。

```
~/.claude/projects/
  ├── -workspaces-re-terraform-aws/
  │   └── 5e5b7945-xxxx.jsonl
  ├── -home-uzresk-claudecode-bedrock-limiter/
  │   └── 664a89b3-xxxx.jsonl
  └── -home-uzresk-nginx-proxy/
      └── b66af9d9-xxxx.jsonl
```

Anthropic API or Bedrockは以下のように判断しています
- Anthropic API / Max プラン → requestId: "req_011CaK..."（req_ で始まる）
- Bedrock → requestId: ""（空）

## ライセンス

[MIT License](LICENSE) © 2026 uzresk
