# 固定签名交付 · 2026-10-16

本轮仅改构建配置、脚本与文档，继续在 codex/m3-player；不改功能代码、Keychain条目或访问控制，不合并main、不建PR。

## 身份与流程

- 现有有效身份：`R2-Tools Dev`，`security find-identity -v -p codesigning` 可用，`security verify-cert -p codeSign` 通过；未新建证书、未导出私钥或修改证书信任。
- 证书 SHA-1：`0EEE41C8B2328176C2A3AE2A1E805F97BD274857`。
- 到期：2027-10-15 02:37:11 UTC，即 2027-10-14 22:37:11 EDT。
- `Tools/build_app.sh Debug` 或 `Release` 在 Xcode clean build 阶段固定 Manual 身份签名，校验 strict/deep 与实际证书指纹后整体替换唯一入口 `build/Lingoholism.app`。不会事后补签；身份缺失或校验失败停止，不回退 ad-hoc。
- 签名元数据保存于被Git忽略的 `build/signing-info.txt`；生成器两种macOS配置与 `Tools/verify.sh` 同步使用固定身份。iOS模拟器空壳维持原无签名构建，不作为交付App保留。
- README 当前命令与 agent.md 永久规范已更新；历史交付文档中的 ad-hoc 命令不再用于交付。

## 验证证据

| 检查 | 结果 |
| --- | --- |
| 两次完整 Debug clean build | 均成功，strict/deep签名验证通过 |
| 第一次启动授权 | 用户明确确认已点“始终允许” |
| 第二次 Debug 启动 | R2两密钥与DeepSeek API Key直接显示已保存，无再次授权步骤 |
| 第二次 Debug R2测试 | 直接成功，返回3条索引 |
| Debug代码散列 | 两次相同：`ec1fbb16e9b3794ff64a3d836fd430a893c29a62`，因未改源码，不能单凭此证明变化后的授权复用 |
| Release交叉构建 | 成功、签名通过，CDHash为`00fab1bb54eccbc5e7a6b3d08ff33d40ed9079f6`，与Debug不同 |
| 指定要求 | Debug/Release均为下述相同要求，绑定identifier与证书leaf |
| Release密钥读取 | 用户确认再次出现系统钥匙串密码框；不同散列免弹窗验收失败 |
| 现有测试 | 本轮重新运行18项，0失败 |
| 脚本语法 | build_app.sh / verify.sh 的 zsh -n通过 |

```
designated => identifier "com.slade2.lingoholism.mac.v1" and certificate leaf = H"0eee41c8b2328176c2a3ae2a1e805f97bd274857"
```

当前唯一交付入口为固定签名的Release构建。R2测试仅访问已配置服务；没有读取展示密钥内容或提交索引、用户数据。

## 错误与安全边界

第一次提取证书的 codesign 可选参数写法错误，修为 `--extract-certificates=路径`；失败时原交付App保留。固定签名Debug初始产物虽通过签名校验但启动被系统拒绝，诊断涉及调试动态库签名；最终在构建配置关闭自动注入调试权限与Debug动态库布局（`CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO`、`ENABLE_DEBUG_DYLIB=NO`），可正常启动。未单独证明其中一个设置就是唯一原因。

App Sandbox、原文件只读/书签/网络客户端权限与 Hardened Runtime 全保留，没有增加 disable-library-validation，没有关闭系统校验，没有放宽Keychain ACL或迁移密钥。Debug交付不含 get-task-allow，调试器附加未验证。

## 未完成验收

两次相同Debug构建的授权复用已观察到；用户随后明确确认不同代码散列Release再次出现授权框，因此目标未达成。不能把固定证书构建已完成等同于弹窗已消除。

只读读取本App既有条目的SecAccess/ACL元数据（未请求密码数据）发现：可信应用列表有多个历史构建路径，另有partition list仅包含`cdhash:00fab1bb54eccbc5e7a6b3d08ff33d40ed9079f6`。该值是本次Release散列，不是证书指纹。macOS本机`man security`明确说明partition list是基于代码签名限制条目访问的额外ACL参数；这一限制与不同散列再次授权的现象吻合，但没有前一次ACL快照，不能声称完整证明其变化过程。

本轮未修改任何ACL或partition list、未删除/重建条目、未要求再次输入密钥。仅固定自签证书在当前环境尚不足以达到目标，后续方案需另外评估；不会放宽权限来交差。证书到期或更换身份后也可能需要重新授权。
