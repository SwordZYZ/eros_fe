# 进入设置并返回

用户可以从首页进入设置，打开账号或样式子页，再逐级返回。

## Sub-features

- `account` 窄窗和宽窗下的头像，进入并取消 Web 登录。
- `back` 单栏和双栏的子页返回按钮与窗口控件避让。

## How to get to it (user POV)

底部设置 → 右侧头像 → Web → 返回登录页 → 返回设置。另从设置进入样式 → 主页栏位设置，或搜索 → 快速搜索，再逐级返回。

## Driving it with integration_test

前提是未登录、可见账号入口，使用默认标签布局。

- `ioscase ipad_settings_avatar` 点击底部设置，改变窗口宽度和标题折叠状态，点击唯一的 `UserWidget`。Web 页应有 `InAppWebView`，第一次返回出现 `WEB_LOGIN open and cancel PASS`，第二次返回头像仍可点。核对整个测试成功退出。
- `ioscase ipad_subpage_back` 和 `ioscase ipad_subpage_back --dart-define=IOS_IPAD_SUBPAGE_SPLIT=true` 分别点设置各行及二级入口。核对 `IPAD_SUBPAGE_BACK` 的宽度、避让值、各路由 passed 和返回后的可操作性。实际 iPhone 模拟器改用 `--dart-define=IOS_SUBPAGE_PHONE=true`。

## Gotchas

窗口尺寸和部分边距由测试模拟。WebView 创建成功不证明网站加载或登录成功。账号已登录、安全模式、系统真实窗口控件需另验。冒烟还检查 Documents/Download 下 `.nomedia` 的创建和移除，调用的是路径管理器，未点击设置开关。
