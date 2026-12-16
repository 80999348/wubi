# 五笔86 系统输入法（Delphi / TSF）

用 **Delphi 12（RAD Studio 23.0）** 从零实现的**真正的 Windows TSF 输入法（Text Services Framework）**，
注册后可在记事本、Word、微信、浏览器等任意 TSF 应用中用五笔 86 打字。

> 与之前的「独立打字程序」不同：这是**系统级输入法**，装进 Windows 输入法列表，可全局调用。

![安装自检](ime_installed.png)

## 一、组成文件

| 文件 | 说明 |
|---|---|
| `WubiTsfServer.dll` | TSF 文本服务 DLL（64 位）。实现 `ITfTextInputProcessor`/`ITfKeyEventSink`/`ITfCompositionSink`，内嵌五笔引擎 |
| `WubiReg.exe` | 注册工具：COM 注册 + TSF 语言配置/类别注册 + 加入用户输入法列表 |
| `wubi86.dict.txt` | 五笔 86 码表（DLL 同目录加载） |
| `install.bat` / `uninstall.bat` | 一键安装/卸载（自动请求管理员权限） |
| `WubiSmoke.exe` | 进程内功能测试 |
| `src/` | 源码：`WubiTsfService.pas`（TSF 服务）、`WubiTsfModule.pas`（COM 服务管线）、`WubiTsfGuids.pas`、复用 `..\src\WubiEngine.pas` |

## 二、编译

```bat
set LIB=C:\Program Files (x86)\Embarcadero\Studio\23.0\lib\Win64\release
dcc64 -B -U"..\src;.;%LIB%" -I"%LIB%" -E"." WubiTsfServer.dpr
dcc64 -B -U"..\src;.;%LIB%" -I"%LIB%" -E"." WubiReg.dpr
```

> 注：本机安装缺少 `ComObj/ComServ` 的 dcu，故服务未用 `TComObject`，而是**手写 IClassFactory + DllGetClassObject + DllRegisterServer**（见 `WubiTsfModule.pas`），注册写 HKCU 免管理员完成 COM 部分。

## 三、安装 / 使用

1. **右键 `install.bat` → 以管理员身份运行**（TSF 语言配置/类别需写 HKLM，必须管理员）。
2. 安装完成后：按 **Win+空格** 或点任务栏语言栏，选择「**五笔输入法**」。
3. 打字：输入五笔字母编码 → 按 **空格** 上屏第一个候选；**数字 1~9** 选候选；**退格** 改码；**Esc** 取消。
   - 例：`wq`+空格 → 你；`khlg`+空格 → 中国；`a`+空格 → 工；`trwu`+空格 → 我们。
4. 卸载：右键 `uninstall.bat` → 以管理员身份运行。

## 四、工作原理（TSF）

- Windows 的 TSF 框架（ctfmon）在启用输入法的应用进程里，通过 COM 创建我们的 `WubiTsfServer.dll` 中的文本服务对象。
- 服务实现 `ITfTextInputProcessor.Activate`：保存线程管理器、注册 `ITfKeyEventSink` 键盘钩子。
- 按键回调 `OnTestKeyDown/OnKeyDown`：拦截字母键，累积五笔编码；用 `ITfComposition` 在光标处显示编码（preedit）；
  查询内嵌五笔引擎得到候选，空格/数字选字后 `ITfRange.SetText` 把中文写入文档并结束组合。
- 注册：`ITfInputProcessorProfiles.AddLanguageProfile`（语言配置「五笔输入法」）+ `ITfCategoryMgr.RegisterCategory`
  （TIP_KEYBOARD 类别）+ `input.dll!InstallLayoutOrTipUserReg`（加入当前用户输入法列表）。

## 五、验证情况

- ✅ DLL 编译通过；`WubiReg` 各注册 HRESULT = 0；HKLM CTF TIP / 语言配置「五笔输入法」/ 键盘类别均已写入。
- ✅ 用户输入法列表（`HKCU\...\User Profile\zh-Hans-CN`）含本输入法，值 = 1（启用）。
- ✅ 进程内测试：`CoCreateInstance` 成功、`svc.Activate` 返回 S_OK。
- ✅ **真实应用已加载本 DLL**：测试期间 `Weixin.exe`、`codearts-agent.exe` 均加载了 `WubiTsfServer.dll`（TSF 激活成功）。
- ⚠️ 本机为**非交互/禁止键盘注入**的会话，无法自动完成「按键→中文上屏」的 GUI 自动化验证；
  请在正常桌面环境下切换「五笔输入法」后手动输入验证。

## 六、已知限制

- 目前仅 64 位 DLL（覆盖 64 位应用）。如需支持 32 位应用，需用 `dcc32` 再编一个 `WubiTsfServer32.dll` 并注册到 `Wow6432Node`。
- 候选窗为「内联编码 + 空格/数字选择」，尚未实现浮动候选框（可后续增强）。
- 标点为普通输入；暂未做五笔专用中文标点映射。