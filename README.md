# enigma talk

エンドツーエンド暗号化のチャット・通話アプリ（iPhone版）です。

オープンソースの [SimpleX Chat](https://github.com/simplex-chat/simplex-chat) をもとにした**非公式の派生版**で、SimpleX Chat Ltd とは関係がなく、承認も受けていません。SimpleX network と互換性があります。

## 仕組み

このリポジトリには enigma talk の変更分だけが入っています。組み立てるときに、`upstream.txt` に書かれた SimpleX Chat の版を取得し、`overlay/apply.py` で変更を重ねます。

- `overlay/` : 変更するプログラム、アイコン、ロゴ
- `scripts/` : 取得、設定、動作確認
- `.github/workflows/ios.yml` : GitHub上での組み立てと動作確認

暗号化と通信の中核（Haskell）には手を加えていません。

## 組み立て（Mac）

```sh
scripts/checkout-upstream.sh src
```

このあと `src/scripts/ci/ios-sim/build-core.sh`、`prepare-libs.sh`、`src/scripts/ios/update-pbxproj.sh` の順に実行し、Xcode で `src/apps/ios/SimpleX.xcodeproj` を開きます。正確な手順は `.github/workflows/ios.yml` にあります。

## 秘密の情報

サーバーのアドレスにはパスワードが含まれます。リポジトリには入れず、GitHub Actions の Secret `ENIGMA_SERVERS`（4行: smp, xftp, stun, turn）に保存します。組み立てたアプリにはこの値が入るため、公開の場所に置かないでください。

## 今の制限

- アプリを閉じている間の即時通知と着信は、まだ使えません。
- 「チャンネル」は対象外です。

## ライセンス

[GNU AGPL v3](LICENSE)。SimpleX の名称とロゴは SimpleX Chat Ltd の商標です。
