# LibraryMove（资源库整理）

在 App 资源库（App Library）内，把单个 App 从一个系统分类手动移动到另一个普通分类；不新建自定义分组。

- 注入进程：`com.apple.springboard`
- 交互：长按资源库内单个 App，在系统菜单追加「移动到…」子菜单，选择目标普通分类。
- 归属权威表：`SBHLibraryCategoryMap._sortedApplicationIdentifiersByCategoryIdentifier`（key=类别标识，value=bundleID 数组）。
- 派生类「建议」「最近添加」不作为移动目标。

## 构建

- Rootless only，SDK iPhoneOS 16.5，最低 iOS 15.0，arm64 + arm64e
- Logos internal generator：`method_setImplementation` 纯 runtime，不链 CydiaSubstrate / libellekit
- CI：GitHub Actions（macos-15 / Xcode 16.4），版本 `5.2.0-<run_number>`

## 真机日志

| 文件 | 说明 |
|---|---|
| `/var/mobile/Library/AxsLibraryMove.log` | 运行 / hook / 异常诊断输出 |
| `/var/mobile/Library/AxsLibraryMove.install.log` | postinst 安装就位记录 |
| `/var/mobile/Library/AxsLibraryMove.ctor` | dylib 被加载标记 |

卸载（remove/purge）时 postrm 自动清理以上残留。
