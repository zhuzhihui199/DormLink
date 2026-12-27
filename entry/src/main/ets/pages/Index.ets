import { router, promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import {
  Condition, defaultDevices, defaultRules, DeviceState, DeviceType, EnvState, ExecLog, Rule
} from '../model/Models';
import { RuleEngine } from '../service/RuleEngine';
import { AppState, scenePresets, Store } from '../service/Store';
import { ScenePreset } from '../model/Models';

@Entry
@Component
struct Index {
  @State devices: DeviceState[] = [];
  @State rules: Rule[] = [];
  @State logs: ExecLog[] = [];
  @State env: EnvState = new EnvState();
  @State summary: string = '尚未执行联动检查';
  @State conflictMsg: string = '';
  @State activeTab: number = 0;
  @State loadedFromDisk: boolean = false;

  private tabs: TabsController = new TabsController();
  private scenes: ScenePreset[] = scenePresets();

  async aboutToAppear(): Promise<void> {
    await this.loadState();
  }

  onPageShow(): void {
    this.reloadRules();
  }

  private async loadState(): Promise<void> {
    const store: Store = Store.getInstance();
    const ctx = getContext(this) as common.UIAbilityContext;
    await store.init(ctx);
    const saved: AppState | null = await store.load();
    if (saved !== null && saved.devices.length > 0) {
      this.devices = saved.devices;
      this.rules = saved.rules.length > 0 ? saved.rules : defaultRules();
      this.logs = saved.logs;
      this.env = saved.env;
      this.loadedFromDisk = true;
      this.summary = `已从本地恢复上次数据：${this.devices.length} 台设备 / ${this.rules.length} 条规则`;
    } else {
      this.devices = defaultDevices();
      this.rules = defaultRules();
      this.logs = [];
      this.env = new EnvState();
      await this.persist();
    }
  }

  private async reloadRules(): Promise<void> {
    const store: Store = Store.getInstance();
    if (!store.ready) {
      return;
    }
    const state: AppState | null = await store.load();
    if (state !== null && state.rules.length > 0) {
      this.rules = state.rules;
    }
  }

  private async persist(): Promise<void> {
    const store: Store = Store.getInstance();
    await store.save(new AppState(this.devices, this.rules, this.logs, this.env));
  }

  private nowText(): string {
    const d: Date = new Date();
    const h: number = d.getHours();
    const m: number = d.getMinutes();
    const s: number = d.getSeconds();
    const hh: string = h < 10 ? `0${h}` : `${h}`;
    const mm: string = m < 10 ? `0${m}` : `${m}`;
    const ss: string = s < 10 ? `0${s}` : `${s}`;
    return `${hh}:${mm}:${ss}`;
  }

  private async runEngine(sceneName: string): Promise<void> {
    const plan = RuleEngine.evaluate(this.rules, this.devices, this.env);
    if (plan.length === 0) {
      this.summary = '当前环境未命中任何规则，设备保持原状态';
      this.conflictMsg = '';
      await this.persist();
      return;
    }
    this.devices = RuleEngine.apply(this.devices, plan);
    const ruleCountSet: string[] = [];
    let appliedCount: number = 0;
    for (let i = 0; i < plan.length; i++) {
      if (!ruleCountSet.includes(plan[i].ruleId)) {
        ruleCountSet.push(plan[i].ruleId);
      }
      if (!plan[i].conflict) {
        appliedCount++;
      }
    }
    const newLogs: ExecLog[] = RuleEngine.toLogs(plan, this.nowText(), sceneName);
    const merged: ExecLog[] = newLogs;
    for (let i = 0; i < this.logs.length; i++) {
      if (merged.length >= 60) {
        break;
      }
      merged.push(this.logs[i]);
    }
    this.logs = merged;
    const conflicts: string[] = RuleEngine.conflictDevices(plan);
    this.conflictMsg = conflicts.length > 0 ? `冲突裁决：${conflicts.join('、')} 同时被多条规则控制，已按优先级采用高优先级动作` : '';
    this.summary = `命中 ${ruleCountSet.length} 条规则，依次执行 ${appliedCount} 个动作，共 ${plan.length} 条记录`;
    await this.persist();
    promptAction.showToast({ message: this.summary, duration: 2000 });
  }

  private async toggleDevice(id: string, isOn: boolean): Promise<void> {
    const next: DeviceState[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      const d: DeviceState = this.devices[i];
      if (d.id === id) {
        const level: number = isOn ? (d.level > 0 ? d.level : 60) : 0;
        next.push(new DeviceState(d.id, d.name, d.type, isOn, level));
      } else {
        next.push(new DeviceState(d.id, d.name, d.type, d.power, d.level));
      }
    }
    this.devices = next;
    this.summary = '已手动调整设备，状态已保存到本地';
    await this.persist();
  }

  private async stepLevel(id: string, delta: number): Promise<void> {
    const next: DeviceState[] = [];
    for (let i = 0; i < this.devices.length; i++) {
      const d: DeviceState = this.devices[i];
      if (d.id === id) {
        let level: number = d.level + delta;
        if (level > 100) {
          level = 100;
        }
        if (level < 0) {
          level = 0;
        }
        next.push(new DeviceState(d.id, d.name, d.type, level > 0, level));
      } else {
        next.push(new DeviceState(d.id, d.name, d.type, d.power, d.level));
      }
    }
    this.devices = next;
    await this.persist();
  }

  private async toggleRule(id: string, enabled: boolean): Promise<void> {
    const next: Rule[] = [];
    for (let i = 0; i < this.rules.length; i++) {
      const r: Rule = this.rules[i];
      if (r.id === id) {
        next.push(new Rule(r.id, r.name, r.priority, r.conditions, r.actions, enabled));
      } else {
        next.push(new Rule(r.id, r.name, r.priority, r.conditions, r.actions, r.enabled));
      }
    }
    this.rules = next;
    await this.persist();
  }

  private async loadScene(scene: ScenePreset): Promise<void> {
    this.env = new EnvState(scene.temperature, scene.light, scene.presence);
    await this.runEngine(`场景演练·${scene.name}`);
  }

  private async resetAll(): Promise<void> {
    this.devices = defaultDevices();
    this.rules = defaultRules();
    this.logs = [];
    this.env = new EnvState();
    this.summary = '已重置为默认设备与规则';
    this.conflictMsg = '';
    await this.persist();
  }

  private actionTextOf(rule: Rule): string {
    let text: string = '';
    for (let i = 0; i < rule.actions.length; i++) {
      if (i > 0) {
        text += ' + ';
      }
      let name: string = rule.actions[i].deviceId;
      for (let j = 0; j < this.devices.length; j++) {
        if (this.devices[j].id === rule.actions[i].deviceId) {
          name = this.devices[j].name;
        }
      }
      text += `${name}${rule.actions[i].power ? '开启' : '关闭'}`;
    }
    return text;
  }

  @Builder
  envCard() {
    Column({ space: 10 }) {
      Row() {
        Text('模拟环境数据').fontSize(17).fontWeight(FontWeight.Bold).fontColor('#111827')
        Blank()
        Text('Mock').fontSize(12).fontColor('#2563EB')
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
          .backgroundColor('#E0EAFF').borderRadius(6)
      }.width('100%')

      Row() {
        Text('温度').fontSize(15).fontColor('#374151').width(70)
        Slider({ value: this.env.temperature, min: 10, max: 40, step: 1 })
          .layoutWeight(1)
          .onChange((v: number) => {
            this.env = new EnvState(Math.round(v), this.env.light, this.env.presence);
          })
        Text(`${this.env.temperature}℃`).fontSize(15).fontWeight(FontWeight.Medium).width(60)
          .textAlign(TextAlign.End).fontColor('#111827')
      }.width('100%')

      Row() {
        Text('光照').fontSize(15).fontColor('#374151').width(70)
        Slider({ value: this.env.light, min: 0, max: 1000, step: 10 })
          .layoutWeight(1)
          .onChange((v: number) => {
            this.env = new EnvState(this.env.temperature, Math.round(v), this.env.presence);
          })
        Text(`${this.env.light}lx`).fontSize(15).fontWeight(FontWeight.Medium).width(60)
          .textAlign(TextAlign.End).fontColor('#111827')
      }.width('100%')

      Row() {
        Text('人体存在').fontSize(15).fontColor('#374151').width(70)
        Text(this.env.presence > 0 ? '有人在宿舍' : '宿舍无人').fontSize(15).fontColor('#6B7280')
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: this.env.presence > 0 })
          .selectedColor('#2563EB')
          .onChange((isOn: boolean) => {
            this.env = new EnvState(this.env.temperature, this.env.light, isOn ? 1 : 0);
          })
      }.width('100%')
    }
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(14)
    .width('100%')
  }

  @Builder
  deviceCard(d: DeviceState) {
    Row({ space: 12 }) {
      Text(DeviceType.icon(d.type)).fontSize(26)
      Column({ space: 4 }) {
        Text(d.name).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#111827')
        Text(`${DeviceType.label(d.type)} · ${d.statusText()}`)
          .fontSize(13).fontColor(d.power ? '#059669' : '#9CA3AF')
      }.alignItems(HorizontalAlign.Start).layoutWeight(1)
      Row({ space: 6 }) {
        Button('−')
          .width(32).height(32).padding(0).fontSize(16)
          .backgroundColor('#F3F4F6').fontColor('#374151')
          .onClick(() => {
            this.stepLevel(d.id, -10);
          })
        Button('+')
          .width(32).height(32).padding(0).fontSize(16)
          .backgroundColor('#F3F4F6').fontColor('#374151')
          .onClick(() => {
            this.stepLevel(d.id, 10);
          })
        Toggle({ type: ToggleType.Switch, isOn: d.power })
          .selectedColor('#2563EB')
          .onChange((isOn: boolean) => {
            this.toggleDevice(d.id, isOn);
          })
      }
    }
    .padding(14)
    .backgroundColor(Color.White)
    .borderRadius(14)
    .width('100%')
  }

  @Builder
  ruleCard(r: Rule) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(r.name).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#111827')
        Text(`P${r.priority}`)
          .fontSize(11).fontColor(Color.White)
          .backgroundColor(r.priority >= 8 ? '#DC2626' : '#2563EB')
          .borderRadius(4).padding({ left: 6, right: 6, top: 1, bottom: 1 })
        if (r.conditions.length >= 2) {
          Text('双条件')
            .fontSize(11).fontColor('#7C3AED')
            .backgroundColor('#EDE9FE').borderRadius(4)
            .padding({ left: 6, right: 6, top: 1, bottom: 1 })
        }
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: r.enabled })
          .selectedColor('#2563EB')
          .onChange((isOn: boolean) => {
            this.toggleRule(r.id, isOn);
          })
      }.width('100%')

      Text(`条件：${r.conditionText()}`).fontSize(13).fontColor('#4B5563').width('100%')
      Text(`动作：${this.actionTextOf(r)}`).fontSize(13).fontColor('#4B5563').width('100%')

      Row() {
        Text(r.enabled ? '已启用' : '已停用')
          .fontSize(12).fontColor(r.enabled ? '#059669' : '#9CA3AF')
        Blank()
        Button('编辑')
          .height(28).fontSize(13).padding({ left: 12, right: 12 })
          .backgroundColor('#EFF6FF').fontColor('#2563EB')
          .onClick(() => {
            router.pushUrl({ url: 'pages/RuleEdit', params: { id: r.id } });
          })
      }.width('100%')
    }
    .padding(14)
    .backgroundColor(Color.White)
    .borderRadius(14)
    .width('100%')
    .opacity(r.enabled ? 1 : 0.7)
  }

  @Builder
  sceneCard(s: ScenePreset) {
    Column({ space: 8 }) {
      Row() {
        Text(s.name).fontSize(16).fontWeight(FontWeight.Medium).fontColor('#111827')
        Blank()
        Text('环境场景').fontSize(11).fontColor('#2563EB')
          .backgroundColor('#E0EAFF').borderRadius(4)
          .padding({ left: 6, right: 6, top: 1, bottom: 1 })
      }.width('100%')
      Text(s.desc).fontSize(13).fontColor('#6B7280').width('100%')
      Button('载入环境并演练')
        .width('100%').height(38).fontSize(14)
        .backgroundColor('#2563EB')
        .onClick(() => {
          this.loadScene(s);
        })
    }
    .padding(14)
    .backgroundColor(Color.White)
    .borderRadius(14)
    .width('100%')
  }

  @Builder
  logRow(l: ExecLog) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text(`#${l.order}`)
          .fontSize(11).fontColor('#2563EB').backgroundColor('#EFF6FF')
          .borderRadius(4).padding({ left: 5, right: 5, top: 1, bottom: 1 })
        Text(l.ruleName).fontSize(14).fontWeight(FontWeight.Medium).fontColor('#111827')
        if (l.conflict) {
          Text('冲突')
            .fontSize(11).fontColor(Color.White).backgroundColor('#DC2626')
            .borderRadius(4).padding({ left: 5, right: 5, top: 1, bottom: 1 })
        }
        Blank()
        Text(l.time).fontSize(12).fontColor('#9CA3AF')
      }.width('100%')
      Text(`场景：${l.sceneName}　条件：${l.conditionText}`).fontSize(12).fontColor('#6B7280').width('100%')
      Text(`动作：${l.actionText}`)
        .fontSize(12)
        .fontColor(l.conflict ? '#DC2626' : '#059669')
        .width('100%')
    }
    .padding(12)
    .backgroundColor(Color.White)
    .borderRadius(12)
    .width('100%')
  }

  @Builder
  overviewTab() {
    Scroll() {
      Column({ space: 12 }) {
        this.envCard()

        Button('执行联动检查')
          .width('100%').height(44).fontSize(16).fontWeight(FontWeight.Medium)
          .backgroundColor('#2563EB')
          .onClick(() => {
            this.runEngine('手动模拟');
          })

        Column({ space: 4 }) {
          Text(this.summary).fontSize(13).fontColor('#374151').width('100%')
          if (this.conflictMsg.length > 0) {
            Text(this.conflictMsg).fontSize(12).fontColor('#DC2626').width('100%')
          }
        }
        .width('100%').padding(12)
        .backgroundColor('#F9FAFB').borderRadius(10)

        Row() {
          Text('可控设备').fontSize(17).fontWeight(FontWeight.Bold).fontColor('#111827')
          Blank()
          Text(`共 ${this.devices.length} 类`).fontSize(12).fontColor('#6B7280')
        }.width('100%')

        ForEach(this.devices, (d: DeviceState) => {
          this.deviceCard(d)
        }, (d: DeviceState) => `${d.id}_${d.power}_${d.level}`)
      }
      .padding(16)
      .width('100%')
    }
    .width('100%').height('100%')
    .backgroundColor('#F2F4F7')
  }

  @Builder
  rulesTab() {
    Scroll() {
      Column({ space: 12 }) {
        Row() {
          Text(`联动规则（${this.rules.length}）`).fontSize(17).fontWeight(FontWeight.Bold).fontColor('#111827')
          Blank()
          Button('＋ 新增')
            .height(32).fontSize(13)
            .backgroundColor('#2563EB')
            .onClick(() => {
              router.pushUrl({ url: 'pages/RuleEdit', params: { id: '' } });
            })
        }.width('100%')

        Text('规则按优先级从高到低执行；同优先级按规则编号顺序执行，多条规则控制同一设备时由高优先级覆盖。')
          .fontSize(12).fontColor('#6B7280').width('100%')

        ForEach(this.rules, (r: Rule) => {
          this.ruleCard(r)
        }, (r: Rule) => r.id)
      }
      .padding(16).width('100%')
    }
    .width('100%').height('100%')
    .backgroundColor('#F2F4F7')
  }

  @Builder
  scenesTab() {
    Scroll() {
      Column({ space: 12 }) {
        Text('环境场景演练').fontSize(17).fontWeight(FontWeight.Bold).fontColor('#111827').width('100%')
        Text('选择一组预设环境，一键载入并触发规则引擎，观察设备联动结果与执行顺序。')
          .fontSize(12).fontColor('#6B7280').width('100%')

        ForEach(this.scenes, (s: ScenePreset) => {
          this.sceneCard(s)
        }, (s: ScenePreset) => s.name)

        Button('重置为默认设备与规则')
          .width('100%').height(42).fontSize(14)
          .backgroundColor('#FEF2F2').fontColor('#DC2626')
          .onClick(() => {
            this.resetAll();
          })
      }
      .padding(16).width('100%')
    }
    .width('100%').height('100%')
    .backgroundColor('#F2F4F7')
  }

  @Builder
  logsTab() {
    Scroll() {
      Column({ space: 10 }) {
        Row() {
          Text(`执行日志（${this.logs.length}）`).fontSize(17).fontWeight(FontWeight.Bold).fontColor('#111827')
          Blank()
          Button('清空')
            .height(30).fontSize(12).backgroundColor('#F3F4F6').fontColor('#374151')
            .onClick(async () => {
              this.logs = [];
              await this.persist();
            })
        }.width('100%')

        if (this.logs.length === 0) {
          Text('暂无记录，去“环境与设备”页执行一次联动检查').fontSize(13).fontColor('#9CA3AF')
            .width('100%').padding(20).textAlign(TextAlign.Center)
        }

        ForEach(this.logs, (l: ExecLog) => {
          this.logRow(l)
        }, (l: ExecLog) => l.id)
      }
      .padding(16).width('100%')
    }
    .width('100%').height('100%')
    .backgroundColor('#F2F4F7')
  }

  build() {
    Column() {
      Row() {
        Column({ space: 2 }) {
          Text('智舍联动').fontSize(20).fontWeight(FontWeight.Bold).fontColor(Color.White)
          Text('智能宿舍自动化规则编排实验室')
            .fontSize(12).fontColor('#C7D2FE')
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Text(this.loadedFromDisk ? '本地已恢复' : '默认数据')
          .fontSize(11).fontColor('#1E3A8A')
          .backgroundColor('#DBEAFE').borderRadius(6)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 })
      }
      .width('100%').padding({ left: 16, right: 16, top: 14, bottom: 14 })
      .backgroundColor('#1D4ED8')

      Tabs({ barPosition: BarPosition.End, index: this.activeTab, controller: this.tabs }) {
        TabContent() {
          this.overviewTab()
        }.tabBar('环境设备')

        TabContent() {
          this.rulesTab()
        }.tabBar('规则')

        TabContent() {
          this.scenesTab()
        }.tabBar('场景')

        TabContent() {
          this.logsTab()
        }.tabBar('日志')
      }
      .barHeight(56)
      .layoutWeight(1)
      .onChange((index: number) => {
        this.activeTab = index;
      })
    }
    .width('100%').height('100%')
    .backgroundColor('#F2F4F7')
  }
}
