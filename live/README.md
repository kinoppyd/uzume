# ライブコメントを使う

登壇者はスライドをローカルのChromeで開き、聴講者には投稿ページだけを案内します。投稿ページは参加URLを知る人が匿名で使えます。投稿前に会場での表示、記録、後日公開の可能性を知らせます。

## 手元で試す

ルートで `bundle install` と `npm ci --ignore-scripts` を済ませ、ターミナルを3つ使います。

**1. ローカルのコメントサービスを起動**

```sh
npm run live:dev
```

MiniflareでWorkerとDurable Objectsを127.0.0.1のポート8787で動かします。デモのデータは一時的です。サービスを止める前に記録を取得してください。

**2. ルームを作り、登壇画面を開く**

```sh
export UZUME_ADMIN_KEY=local-demo
bin/uzume live start --config examples/comments/settings.json
bin/uzume present examples/motion/deck.md --live --port 3003
```

- [登壇画面](http://127.0.0.1:3003/#loop/first)に「接続済み」と出たら、ターミナルに表示された参加URLを同じPCの別ウィンドウで開きます。投稿すると、スライドの右端から左端へ黒い縁取りの白いコメントが流れます。サイドバーや非表示に切り替えても受信と記録は続きます。
- QRコードは端末と `recordings/<ルームID>.png` に出力します。ローカルの参加URLは別の端末からアクセスできません。実際にスマホから参加する場合は[本番用の設定](#本番用の設定)に従って投稿サービスを公開してください。
- ルームIDは現在のディレクトリの `.uzume-room` に保存します。ルームごとに登壇タブは1つです。後から接続したタブが進行を担当します。

**3. 記録を取得して終了する**

```sh
export UZUME_ADMIN_KEY=local-demo
bin/uzume live export
bin/uzume live close
```

`export` は途中のバックアップ用です。`close` は受付を終了して全投稿をもう一度保存し、成功後に `.uzume-room` を外します。保存先は表示された `recordings/*.json` です。既存ファイルの上書きはしません。再取得は保存期限内に `UZUME_ROOM=<ルームID> bin/uzume live export` で行えます。管理用コマンドは同じ作業ディレクトリで実行してください。

## 公開後の再生

JSONをコピーして投稿内容を確認し、掲載しない投稿を削除します。登壇後に原稿を変更するときはページとステップのIDを保持します。自動IDを使う場合は登壇前に `assign-ids` で固定してください。次の例は[架空の投稿](../examples/comments/reviewed.json)を使います。

```sh
bin/uzume build examples/motion/deck.md --target web \
  --comments examples/comments/reviewed.json \
  --base-url https://example.org/talk/ -o dist/replay
ruby -run -e httpd dist/replay -b 127.0.0.1 -p 3004
```

[コメント付きのステップ](http://127.0.0.1:3004/#loop/first)で700ms後と2400ms後に表示されます。ステップを離れるとタイマーを破棄し、戻ると最初から再生します。サイドバーが既定で、固定オーバーレイと非表示にも切り替えられます。非表示でも公開JSONは誰でも読めます。公開専用の新しい出力先を使い、配信するのは生成物だけにしてください。元の記録を `assets/` に置かないでください。

## 本番用の設定

[Workerの設定](wrangler.toml)はSQLiteを使うDurable Objectの初回マイグレーションを含みます。Cloudflareの対象アカウントでWranglerを設定し、[Workerのシークレット](https://developers.cloudflare.com/workers/configuration/secrets/)に推測困難な専用の `ADMIN_KEY` を登録します。ローカル専用の `local-demo` は使わないでください。次の操作は外部にWorkerを作成・公開します。

```sh
cd live
npx wrangler deploy
npx wrangler secret put ADMIN_KEY
```

登壇PCの環境変数 `UZUME_LIVE_URL` に発行されたHTTPSオリジンを、`UZUME_ADMIN_KEY` に同じ秘密値をセットし、ルートで「[手元で試す](#手元で試す)」の手順2と3を実行します。管理鍵には登録した値を使ってください。秘密値を原稿や配信フォルダに書かないでください。ルーム作成、登壇用トークン取得、終了、記録取得には管理鍵が必要です。登壇ランタイムはルーム専用のトークンを使います。APIの交換箇所は[CLI側のBackend](../lib/uzume/live.rb)と[ブラウザのWebSocket接続](../runtime/comments.js)です。

## 現在の運用上の制約

- [設定例](../examples/comments/settings.json)の `limit` は投稿の最大文字数（既定120、最大500）、`interval` は投稿間隔（既定2500ms）、`blocked` は正規化後に部分一致で除外する語、`visible` は登壇画面の同時表示上限（既定5、最大12）です。
- 登壇時はコメントの表示幅に応じて約4.5〜6秒でスライドを横切ります。スライド幅の半分に収まる長さなら約5秒で、長いほど速く流れます。投稿順に上の行から使い、上限を超えると最も古いコメントを置き換えます。ステップが変わると表示を消します。サイドバーや端末で動きを減らす設定を使った場合は、投稿から10秒間静止表示します。
- 連投制限はルーム内の接続元IPをメモリ上で短時間比較します。永続的な投稿者IDは作りません。同じWi-FiなどでIPを共有する人にも制限がかかり、Workerの再起動時に制限はリセットされます。投稿内容はテキストとして表示します。人手での事前承認や通報機能はありません。
- 登壇開始前は投稿を受け付けません。切断中は最後に通知されたステップの経過時間で記録し、復帰したら現在位置を送ります。切断中の投稿は登壇画面にまとめて流さず、記録に残します。再訪時には時間をリセットし、同じステップの投稿は公開時にまとめて再生します。実際の進行とずれた投稿は公開前に調整してください。
- ルーム作成から7日後にサーバー側の削除を予約します。ローカル記録はCLIで取得した時点のものです。ローカルへの常時同期は行いません。
- [特許第6526304号の請求項](https://patents.google.com/patent/JP6526304B2/ja#claims)と[特許庁資料](https://www.jpo.go.jp/resources/report/takoku/document/zaisanken_kouhyou/2023_04.pdf#page=732)を参照しました。Uzumeは投稿順で表示行を割り当て、動画の再生時刻やコメント同士の重なり・追いつきの判定は使いません。権利の現況や他の関連特許を含め、非侵害の判断はしていません。
