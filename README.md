# 王旁-五笔输入法（wubi）

用 **Delphi** 从零实现的 Windows **五笔 86** 输入法家族，包含两部分：

- **系统级 TSF 输入法**（`ime/`）：注册进 Windows 输入法列表，可在记事本、Word、微信、浏览器等任意 TSF 应用里打五笔。
- **独立打字练习程序**（`exercise/`）：一个可视化窗口，可实时演示「输入编码 → 候选上屏」的完整过程。

核心是一个纯 Delphi 编写的五笔引擎（`src/WubiEngine.pas`），负责码表加载与前缀候选查询排序，二者共用。

![打字练习程序](docs/screenshot.png)

---

## 一、目录结构

```
wubi/
├── dat/          五笔 86 码表（引擎数据源）
├── src/          共享核心源码（五笔引擎 + 练习程序主窗体）
├── exercise/     独立打字练习程序（VCL GUI，可执行）
├── ime/          系统级 TSF 输入法（DLL + 注册工具 + 安装脚本）
│   ├── v3/       历史构建快照（早期版本 DLL 与码表）
│   └── x86/      32 位版本编译产物
├── tests/        引擎控制台冒烟测试
├── docs/         运行日志、自测结果、界面截图
└── reference/    第三方参考实现（仅作架构参考，非本项目代码）
```

| 目录 | 作用 | 关键文件 |
|---|---|---|
| `dat/` | 五笔 86 码表。`wubi86_raw.dict.yaml` 为 Rime 原始格式（含造词规则、词条、权重）；`wubi86.dict.txt` 为引擎可直接加载的「编码 → 字词 → 权重」制表符（TSV）格式，约 13.6 万行。 | `wubi86.dict.txt`、`wubi86_raw.dict.yaml` |
| `src/` | 两个程序共用的核心源码。`WubiEngine.pas` 是五笔引擎（加载码表、按前缀查候选、按精确/词优先/权重排序）；`WubiMain.pas` 是练习程序主窗体（纯代码构建 UI，不依赖 .dfm）。 | `WubiEngine.pas`、`WubiMain.pas` |
| `exercise/` | **独立打字练习程序**。编译产物 `WubiIME.exe` 打开即为打字练习窗口；支持 `/shot`（渲染截图）、`/selftest`（端到端打字自测）两个命令行开关。 | `WubiIME.dpr`、`WubiIME.exe` |
| `ime/` | **系统级 TSF 输入法**。`WubiTsfServer.dll` 为 64 位文本服务；`WubiReg.exe` 负责注册 COM/TSF/输入法列表；`install.bat`/`uninstall.bat` 一键安装卸载。详见 [`ime/README.md`](ime/README.md)。 | `WubiTsfServer.dpr`、`WubiTsfService.pas`、`WubiReg.dpr` |
| `ime/v3/` | 历史构建快照：保留早期版本的 `WubiTsfServer.dll`、码表与运行日志，便于回退对照。 | `WubiTsfServer.dll`、`wubi_ime.log` |
| `ime/x86/` | 32 位版本编译产物（供 32 位应用使用），附 32 位卸载脚本。 | `WubiTsfServer.dll`、`WubiReg.exe` |
| `tests/` | 引擎控制台冒烟测试。覆盖一级简码、二/三级简码、全码、词组与「我/特性」同码排序等场景，运行后生成 `test_output.txt`。 | `TestEngine.dpr` |
| `docs/` | 过程文档：运行日志 `run_log.txt`、自测结果 `selftest.txt`、界面截图 `screenshot*.png`。 | `run_log.txt`、`selftest.txt` |
| `reference/` | 第三方开源输入法 **Cassotis IME** 的完整源码，仅作架构与实现思路参考，**不是本项目代码**，不参与构建。 | — |

---

## 二、两个可运行成果

### 1. 系统级 TSF 输入法（`ime/`）

真正的 Windows 输入法（Text Services Framework），注册后进入系统输入法列表，全局可用。

**组成文件**

| 文件 | 说明 |
|---|---|
| `WubiTsfServer.dll` | 64 位 TSF 文本服务，实现 `ITfTextInputProcessor` / `ITfKeyEventSink` / `ITfCompositionSink`，内嵌五笔引擎 |
| `WubiReg.exe` | 注册工具：COM 注册 + TSF 语言配置/类别注册 + 加入当前用户输入法列表 |
| `wubi86.dict.txt` | 五笔 86 码表（与 DLL 同目录加载） |
| `install.bat` / `uninstall.bat` | 一键安装/卸载（自动请求管理员权限） |
| `WubiSmoke.exe` | 进程内功能测试 |

**使用方式**

1. **右键 `install.bat` → 以管理员身份运行**（TSF 语言配置/类别需写 HKLM）。
2. 按 **Win+空格** 或点击任务栏语言栏，选择「**五笔输入法**」。
3. 打字：输入五笔字母编码 → **空格** 上屏第一个候选；**数字 1~9** 选候选；**退格** 改码；**Esc** 取消；**单击左/右 Shift** 中英文切换。
   - 例：`wq`+空格 → 你；`khlg`+空格 → 中国；`trwu`+空格 → 我们。
4. 卸载：右键 `uninstall.bat` → 以管理员身份运行；或点击候选窗上的卸载入口。

![安装自检](ime/ime_installed.png)

### 2. 独立打字练习程序（`exercise/`）

无需安装，直接运行 `WubiIME.exe` 打开打字练习窗口：上方是输入区，下方候选条实时显示编码与候选字，空格/数字选字上屏，带「英文模式」开关。源码复用 `src/WubiEngine.pas` 与 `src/WubiMain.pas`。

命令行开关：

```bat
WubiIME.exe /shot      :: 渲染界面到 docs\screenshot.png 后退出
WubiIME.exe /selftest  :: 端到端打字自测，结果写入 docs\selftest.txt
```

---

## 三、码表数据（`dat/`）

引擎加载的是 `wubi86.dict.txt`，每行三列，制表符分隔：

```
编码 <TAB> 字词 <TAB> 权重
a        工      99454797
g        一      2015124793
khlg     中国    410863159
```

- **编码**：五笔 86 编码（一级/二级/三级简码与全码）。
- **权重**：词频，用于候选排序（数值越大越靠前）。
- `wubi86_raw.dict.yaml` 为 Rime 格式源数据，保留造词规则与完整注解，供重新生成 TSV 使用。

引擎查询时：**精确匹配优先 → 词组优先于单字 → 按权重降序**，并做同字词条去重与最短编码归一。

---

## 四、编译

需要 **Delphi 12（RAD Studio 23.0）** 命令行编译器 `dcc64` / `dcc32`。

**TSF 输入法（ime）**

```bat
set LIB=C:\Program Files (x86)\Embarcadero\Studio\23.0\lib\Win64\release
dcc64 -B -U"..\src;.;%LIB%" -I"%LIB%" -E"." WubiTsfServer.dpr
dcc64 -B -U"..\src;.;%LIB%" -I"%LIB%" -E"." WubiReg.dpr
```

> 本机安装缺少 `ComObj/ComServ` 的 dcu，故服务**手写 COM 管线**（`IClassFactory` + `DllGetClassObject` + `DllRegisterServer`，见 `WubiTsfModule.pas`），COM 注册写 `HKCU`，无需管理员即可完成 COM 部分。

**打字练习程序（exercise，32 位 VCL）**

```bat
dcc32 -B -U"..\src" -E"." WubiIME.dpr
```

**引擎测试（tests）**

```bat
dcc32 -B -U"..\src" -E"." TestEngine.dpr
```

---

## 五、测试与验证

| 测试 | 运行方式 | 产物 |
|---|---|---|
| 引擎冒烟测试 | 运行 `TestEngine.exe`（默认读 `dat\wubi86.dict.txt`） | `tests/test_output.txt` |
| 练习程序端到端自测 | `WubiIME.exe /selftest` | `docs/selftest.txt` |
| TSF 进程内功能测试 | 运行 `WubiSmoke.exe` | `smoke_result.txt` |

当前自测结果（`docs/selftest.txt`，全部 PASS）：

```
trnt  -> 我    wq  -> 你    vbg -> 好
trwu  -> 我们  khlg -> 中国  g   -> 一
```

TSF 安装侧已验证：DLL 编译通过、各注册 HRESULT = 0、语言配置「五笔输入法」/键盘类别写入成功、用户输入法列表启用，且 `Weixin.exe`、`codearts-agent.exe` 等真实应用已成功加载本 DLL（TSF 激活成功）。

---

## 六、工作原理（简述）

- **引擎层**：`TWubiEngine` 将码表按「编码 TAB 字词 TAB 权重」排序后建立前缀索引，查询时二分定位前缀区间，聚合去重并排序输出候选。
- **练习程序**：`WubiMain` 用代码构建 VCL 窗体，捕获字母键累积编码、刷新候选条，空格/数字/退格/Esc 完成上屏与控制。
- **系统输入法**：Windows 的 `ctfmon` 在各应用进程中通过 COM 加载 `WubiTsfServer.dll`；服务在 `Activate` 中注册键盘事件钩子，按键回调累积编码并用 `ITfComposition` 显示内联编码（preedit），选字后用 `ITfRange.SetText` 把中文写入文档。注册通过 `ITfInputProcessorProfiles.AddLanguageProfile` + `ITfCategoryMgr.RegisterCategory` + `input.dll!InstallLayoutOrTipUserReg` 完成。

更详细的 TSF 实现说明见 [`ime/README.md`](ime/README.md)。

---

## 七、已知限制

- 主 DLL 为 64 位（覆盖 64 位应用）；32 位应用需使用 `ime/x86/` 下的 32 位版本并注册到 `Wow6432Node`。
- 候选窗为「浮动候选框 + 内联编码」，标点暂未做五笔专用中文标点映射。
- 自动化验证受限于非交互会话，按键→中文上屏的 GUI 链路建议在正常桌面环境手动确认。

---

## 八、参考与致谢

- 五笔 86 码表源自 Rime `wubi86` 词库。
- 架构与实现思路参考开源项目 **Cassotis IME**（见 `reference/cassotis-ime/`）。
