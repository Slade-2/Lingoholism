# Lingoholism iOS 真机安装（一页说明）

适用于免费 Apple Account 的 Personal Team 开发签名。该方式用于个人开发测试，不是 App Store 分发。Apple 说明：Personal Team 的设备、App ID 和 profile 由 Xcode 管理；安装 profile 在签发 7 天后过期，过期后需重新构建并安装。[Apple Developer：Developer Account](https://developer.apple.com/help/account/basics/about-your-developer-account)

## 首次安装到 iPhone 17 Pro

1. 在 iPhone 打开 **设置 → 隐私与安全性 → 开发者模式**，开启并按提示重启、确认。iOS 需要开发者模式才能运行开发签名的设备 App。[Apple Developer：Run your app on a device](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)
2. 用数据线把 iPhone 连到 Mac；手机出现“信任此电脑”时选择“信任”，并输入手机密码。
3. 在 Mac 打开 Xcode，进入 **Xcode → Settings → Accounts**，添加自己的 Apple Account。
4. 用 Xcode 打开 `Lingoholism.xcodeproj`，选择 **LingoholismiOS** scheme 和 **iPhone 17 Pro** 作为运行设备。
5. 选中 **LingoholismiOS** App target → **Signing & Capabilities**，勾选 **Automatically manage signing**，Team 选择自己的 **Personal Team**。Xcode 会为连接的设备登记并生成开发 profile。[Apple Developer：Code signing for physical devices](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)
6. 点击 Xcode 工具栏的 **Run ▶**。首次运行时若 Xcode 提示登记设备，选择 **Register**；等待构建、签名和安装完成后，在 iPhone 打开 Lingoholism。

## 7 天后重新签名

1. 把 iPhone 连回 Mac，在 Xcode 重新打开同一项目。
2. 选择 **LingoholismiOS** scheme、iPhone 17 Pro 和原来的 **Personal Team**，保持自动签名开启。
3. 点击 **Run ▶**，让 Xcode 重新构建并安装。Apple 规定免费 profile 在签发 7 天后过期；届时必须重建并重装才能继续运行。[Apple Developer：7-day profile expiry](https://developer.apple.com/help/account/basics/about-your-developer-account)

保持 App 安装在手机上，直接用 Xcode 重新运行即可；不要为了续期先删除 App。免费 Personal Team 适用于个人真机开发测试，不能用于 App Store 提交。
