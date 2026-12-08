# Simplified Chinese (zh-Hans) glossary

The words CleanerXcode uses in Simplified Chinese, so new strings stay consistent with the ones already in
`CleanerXcode/Resources/Localizable.xcstrings`. The terms follow the ones macOS shows in Simplified Chinese.
Xcode itself is only in English, so a path inside it (`Xcode › 设置 › 位置`) is translated the same way the
Brazilian Portuguese text does it.

## Style

- Address the user as **你**, as macOS does.
- Full-width punctuation in Chinese sentences: `，。：；？！“”（）`. Keep half-width punctuation in strings
  that have no Chinese, such as `%@ (Xcode)` or `%lld · %@ (%@)`.
- A space between Chinese and Latin letters or numbers: `清理 12 GB`, `3 个模拟器`, `Xcode 版本`. No space
  next to full-width punctuation.
- The ellipsis is a single `…`, as in the macOS menus (`设置…`, `正在计算…`).
- Counts use a measure word: `%lld 个模拟器`, `%lld 项失败`, `%lld 天`. Chinese has a single plural form
  (`other`); add a `zero` form wherever English has one, so 0 reads `没有模拟器` instead of `0 个模拟器`.
  Where English has no `zero`, the translation is a plain string, which works the same as `other` alone.
- When the values of a sentence change order, number them: `%2$lld 个运行时中有 %1$lld 个未下载`.
- “X of Y” counters are written `%1$lld/%2$lld`: `已计算 3/12 个类别`.
- In-progress states start with `正在`: `正在清理…`, `正在下载 iOS 运行时…`.
- Paths in System Settings keep the `›` separator, without quotes: `系统设置 › 隐私与安全性 › 完全磁盘访问权限`.

## Kept in English

Product, folder and file names stay as they are: CleanerXcode, Xcode, xcodebuild, SwiftPM, CocoaPods,
Carthage, CoreSimulator, DerivedData, Archives, Products, Device Support, Provisioning Profiles, dSYM,
`$TMPDIR`, `/tmp`, Stripe, platform names (iOS, watchOS, tvOS, visionOS, macOS).

## Terms

| English | zh-Hans | Note |
| --- | --- | --- |
| app | App | As Apple writes it in Chinese |
| category | 类别 | A cleanup category |
| section | 分组 | Xcode, Simulators, Temporary files, User data |
| item | 项目 | A file or folder to clean |
| clean / cleanup | 清理 | |
| measure (the size) | 计算 | `正在计算…`, `重新计算所有类别` |
| estimated | 预估 | |
| can be freed / freed | 可释放 / 已释放 | |
| Trash | 废纸篓 | Empty the Trash: 清倒废纸篓 |
| goes to the Trash | 移到废纸篓 | |
| permanent | 永久删除 | |
| reset | 重置 | |
| attention / dangerous | 注意 / 危险 | Items that need attention: 需要注意的项目 |
| simulator | 模拟器 | |
| runtime | 运行时 | `iOS 运行时` |
| booted / shut down (simulator state) | 已启动 / 已关闭 | booting: 正在启动; shutting down: 正在关闭 |
| shut down (action) | 关闭 | `立即关闭` |
| unavailable / unusable | 不可用 / 无法使用 | |
| duplicate | 重复项 | |
| earlier version | 早期版本 | |
| download / install | 下载 / 安装 | |
| queued | 排队中 | |
| delete / remove | 删除 / 移除 | Delete for simulators and runtimes; remove for items and rows |
| erase the content | 抹掉内容 | |
| close (Xcode, AI apps) | 退出 | Quitting the app, not closing a window |
| close (a window or sheet) | 关闭 | |
| open (an app is running) | 正在运行 | `Xcode 正在运行` |
| Settings / System Settings | 设置 / 系统设置 | |
| General | 通用 | |
| Login Items | 登录项 | |
| Open at login | 登录时打开 | |
| Privacy & Security | 隐私与安全性 | |
| Full Disk Access | 完全磁盘访问权限 | |
| Locations (Xcode settings) | 位置 | |
| menu bar | 菜单栏 | |
| preferences (Xcode) | 偏好设置 | |
| user data | 用户数据 | |
| cache / logs | 缓存 / 日志 | |
| build products | 构建产物 | |
| package | 软件包 | |
| snippets / breakpoints | 代码片段 / 断点 | |
| symbolicate | 符号化 | |
| check for updates | 检查更新 | |
| donation / support | 捐赠 / 支持 | |
| OK | 好 | |
| Not now | 以后再说 | |
| Try again | 重试 | |
| See / Hide details | 查看 / 隐藏详细信息 | |
