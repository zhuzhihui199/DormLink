# 智舍联动 · 智能宿舍自动化规则编排 App（DormLink）

鸿蒙高级应用开发工程师认证 · 期末大作业（主题三：联动实验室）
作者：朱智慧　学号：20230313150　班级：23物联 1/2（物联网工程（华为班））
开发环境：DevEco Studio 5.0.1.29 Release / HarmonyOS SDK 5.0.5(API 17) / ArkTS / ArkUI

## 一、项目简介

面向高校学生宿舍的日常用电与设备管理场景，把"宿舍里太热要开空调""有人且天黑了才开灯"这类日常判断交给用户自己编排：
用户在"环境设备"页用三个滑块构造宿舍当前环境（温度 10–40℃、光照 0–1000lux、是否有人），在"规则"页新增或修改自动化规则，
点"执行联动检查"后由规则引擎按优先级判定并控制空调、书桌照明、电动窗帘、智能插座四类设备，冲突时按优先级裁决并把过程写入日志，
退出进程后重启可完整恢复设备状态、规则与日志。

## 二、功能清单

| 能力 | 说明 |
|---|---|
| 4 类可控设备 | 宿舍空调、书桌照明、电动窗帘、智能插座，支持开关与 ±10% 档位调节 |
| 3 项环境数据 | 温度、光照、人体存在，Mock 方式由滑块/开关构造 |
| 规则增删改启停 | 5 条内置规则，可新增、编辑、删除、逐条启停，含 1 条双条件规则 |
| 冲突裁决 | 同一设备被多条规则控制时按优先级降序执行，低优先级标记"冲突"并注明被覆盖 |
| 场景演练 | "夏夜入睡""清晨起床"两组预设环境，一键载入并触发联动 |
| 执行日志 | 记录场景名、触发条件、动作、执行序号与冲突标记，最多保留 60 条 |
| 持久化 | Preferences + JSON，保存设备/规则/环境/日志，进程重启后恢复 |

## 三、目录结构

```
DormLink
├─ AppScope/                    应用级配置与资源
├─ entry/
│  ├─ src/main/
│  │  ├─ ets/
│  │  │  ├─ entryability/       应用入口
│  │  │  ├─ entrybackupability/ 备份能力
│  │  │  ├─ model/Models.ets    数据结构与默认数据（DeviceState / Rule / ExecLog / EnvState）
│  │  │  ├─ service/RuleEngine.ets  规则引擎（纯逻辑，可单测）
│  │  │  ├─ service/Store.ets   持久化（Preferences + JSON + revive）
│  │  │  └─ pages/              Index.ets（四页签主界面）、RuleEdit.ets（规则编辑页）
│  │  ├─ resources/             字符串、颜色、页面路由配置
│  │  └─ module.json5           模块配置
│  ├─ src/test/                 本地单元测试（Hypium，7 条用例）
│  └─ src/ohosTest/             设备侧测试入口
├─ build-profile.json5
├─ hvigorfile.ts
└─ oh-package.json5
```

## 四、关键模块说明

- **RuleEngine.evaluate(rules, devices, env)**：过滤掉停用规则与非法规则（条件数为 0 或超过 3、无动作、动作设备 id 为空），
  逐条判定条件（条件之间为"与"关系），命中集合按优先级降序、优先级相同按规则 id 升序排序，随后逐条处理动作；
    若动作指向的设备已被更高优先级的规则占用，则该动作标记 `conflict` 并丢弃，否则占用设备并分配执行序号 `order`。
    - **RuleEngine.apply / toLogs**：只应用非冲突动作生成新的设备数组，并把全部计划项（含被覆盖项）转成日志。
    - **Store.save / load**：整份状态序列化为 JSON 写入 Preferences（`dormlink_store`），读取时用 `revive` 逐字段重建类实例，
      避免 JSON 解析后丢失 `statusText()` 等类方法；解析失败则回退默认设备与规则。

      ## 五、运行方式

      1. DevEco Studio 打开工程根目录，等待依赖同步完成；
      2. 选择 HarmonyOS 模拟器（API 17，1260×2720）或真机，点击 Run；
      3. 进入"环境设备"页拖动温度/光照滑块、切换人体开关，点"执行联动检查"观察设备联动与提示；
      4. 在"规则"页新增/编辑/启停规则，在"场景"页一键演练，在"日志"页查看执行记录。

      ## 六、单元测试

      本地单元测试位于 `entry/src/test`，使用 Hypium 框架，执行 `hvigorw test`：

      ```
      Tests run: 8, Failure: 0, Error: 0, Pass: 8, Ignore: 0
      ```

      自写 7 条用例（其余 1 条为模板自带）：

      | 用例 | 覆盖点 |
      |---|---|
      | normal_highTemperature_turnsOnAc | 高温命中空调制冷 |
      | normal_twoConditions_lightOnlyWhenDarkAndPresent | 双条件规则须两条同时满足 |
      | boundary_temperatureEqualsThreshold_triggers | 阈值边界：28℃ 时 ">=" 命中 |
      | boundary_lightEquals200_notTriggered | 阈值边界：200lux 时 "<200" 不命中 |
      | exception_invalidRules_areIgnored | 非法规则被跳过且不抛异常 |
      | conflict_higherPriorityWins | 优先级冲突裁决 |
      | order_followsPriorityDescending | 执行顺序按优先级降序 |

      ## 七、说明

      本仓库仅包含源码与必要配置文件，不含 `oh_modules`、`build`、`.hvigor` 等编译产物与本地截图，
      拉取后在 DevEco Studio 中同步依赖即可编译运行。
      
