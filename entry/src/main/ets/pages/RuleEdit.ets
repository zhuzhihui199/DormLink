import { router, promptAction } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import {
  Condition, DeviceState, DeviceType, EnvField, EnvState, ExecLog, Rule, RuleAction
} from '../model/Models';
import { AppState, Store } from '../service/Store';

@Entry
@Component
struct RuleEdit {
  @State ruleName: string = '';
  @State priority: number = 5;
  @State ruleEnabled: boolean = true;
  @State conditions: Condition[] = [];
  @State actions: RuleAction[] = [];
  @State devices: DeviceState[] = [];
  @State isNew: boolean = true;
  @State tip: string = '';

  private ruleId: string = '';
  private logsKeep: number = 0;

  async aboutToAppear(): Promise<void> {
    const params = router.getParams() as Record<string, string>;
    if (params !== undefined && params !== null && params.id !== undefined) {
      this.ruleId = params.id;
    }
    const store: Store = Store.getInstance();
    await store.init(getContext(this) as common.UIAbilityContext);
    const state: AppState | null = await store.load();
    if (state !== null) {
      this.devices = state.devices;
      this.logsKeep = state.logs.length;
      if (this.ruleId.length > 0) {
        for (let i = 0; i < state.rules.length; i++) {
          if (state.rules[i].id === this.ruleId) {
            const r: Rule = state.rules[i];
            this.ruleName = r.name;
            this.priority = r.priority;
            this.ruleEnabled = r.enabled;
            this.conditions = r.conditions.map((c: Condition): Condition =>
              new Condition(c.field, c.op, c.value));
            this.actions = r.actions.map((a: RuleAction): RuleAction =>
              new RuleAction(a.deviceId, a.power, a.level));
            this.isNew = false;
          }
        }
      }
    }
    if (this.conditions.length === 0) {
      this.conditions.push(new Condition(EnvField.TEMPERATURE, '>=', 28));
    }
    if (this.actions.length === 0) {
      this.actions.push(new RuleAction(this.deviceIdAt(0), true, 60));
    }
  }

  private deviceIdAt(index: number): string {
    if (this.devices.length === 0) {
      return 'dev_ac';
    }
    return this.devices[index].id;
  }

  private deviceNameOf(id: string): string {
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].id === id) {
        return this.devices[i].name;
      }
    }
    return id;
  }

  private cycleField(index: number): void {
    const next: Condition[] = this.conditions.map((c: Condition): Condition =>
      new Condition(c.field, c.op, c.value));
    const c: Condition = next[index];
    if (c.field === EnvField.TEMPERATURE) {
      c.field = EnvField.LIGHT;
      c.op = '<';
      c.value = 200;
    } else if (c.field === EnvField.LIGHT) {
      c.field = EnvField.PRESENCE;
      c.op = '==';
      c.value = 1;
    } else {
      c.field = EnvField.TEMPERATURE;
      c.op = '>=';
      c.value = 28;
    }
    this.conditions = next;
  }

  private cycleOp(index: number): void {
    const next: Condition[] = this.conditions.map((c: Condition): Condition =>
      new Condition(c.field, c.op, c.value));
    const c: Condition = next[index];
    const ops: string[] = c.field === EnvField.PRESENCE ? ['=='] : ['>=', '<=', '>', '<', '=='];
    let pos: number = ops.indexOf(c.op);
    pos = (pos + 1) % ops.length;
    c.op = ops[pos];
    this.conditions = next;
  }

  private cycleDevice(index: number): void {
    if (this.devices.length === 0) {
      return;
    }
    const next: RuleAction[] = this.actions.map((a: RuleAction): RuleAction =>
      new RuleAction(a.deviceId, a.power, a.level));
    const a: RuleAction = next[index];
    let pos: number = 0;
    for (let i = 0; i < this.devices.length; i++) {
      if (this.devices[i].id === a.deviceId) {
        pos = i;
      }
    }
    pos = (pos + 1) % this.devices.length;
    a.deviceId = this.devices[pos].id;
    this.actions = next;
  }

  private async save(): Promise<void> {
    if (this.ruleName.trim().length === 0) {
      this.tip = '请先填写规则名称';
      return;
    }
    if (this.conditions.length === 0 || this.actions.length === 0) {
      this.tip = '规则至少需要 1 个条件和 1 个动作';
      return;
    }
    const store: Store = Store.getInstance();
    await store.init(getContext(this) as common.UIAbilityContext);
    const state: AppState | null = await store.load();
    const devices: DeviceState[] = state !== null ? state.devices : this.devices;
    let rules: Rule[] = state !== null ? state.rules : [];
    const targetId: string = this.isNew ? `r_${Date.now()}` : this.ruleId;
    const built: Rule = new Rule(targetId, this.ruleName.trim(), this.priority, this.conditions, this.actions,
      this.ruleEnabled);
    let replaced: boolean = false;
    const nextRules: Rule[] = [];
    for (let i = 0; i < rules.length; i++) {
      if (rules[i].id === targetId) {
        nextRules.push(built);
        replaced = true;
      } else {
        nextRules.push(rules[i]);
      }
    }
    if (!replaced) {
      nextRules.push(built);
    }
    rules = nextRules;
    const env: EnvState = state !== null ? state.env : new EnvState();
    const logs: ExecLog[] = state !== null ? state.logs : [];
    await store.save(new AppState(devices, rules, logs, env));
    promptAction.showToast({ message: this.isNew ? '规则已新增并保存' : '规则已更新', duration: 1800 });
    router.back();
  }

  private async removeRule(): Promise<void> {
    const store: Store = Store.getInstance();
    await store.init(getContext(this) as common.UIAbilityContext);
    const state: AppState | null = await store.load();
    if (state === null) {
      return;
    }
    const nextRules: Rule[] = [];
    for (let i = 0; i < state.rules.length; i++) {
      if (state.rules[i].id !== this.ruleId) {
        nextRules.push(state.rules[i]);
      }
    }
    await store.save(new AppState(state.devices, nextRules, state.logs, state.env));
    promptAction.showToast({ message: '规则已删除', duration: 1500 });
    router.back();
  }

  @Builder
  conditionRow(c: Condition, index: number) {
    Row({ space: 8 }) {
      Text('当')
        .fontSize(13).fontColor('#6B7280').width(24)
      Button(EnvField.label(c.field))
        .height(32).fontSize(12).padding({ left: 8, right: 8 })
        .backgroundColor('#EFF6FF').fontColor('#2563EB')
        .onClick(() => {
          this.cycleField(index);
        })
      Button(c.field === EnvField.PRESENCE ? '为' : c.op)
        .height(32).fontSize(12).width(46).padding(0)
        .backgroundColor('#F3F4F6').fontColor('#374151')
        .onClick(() => {
          this.cycleOp(index);
        })
      if (c.field === EnvField.PRESENCE) {
        Text(c.value > 0 ? '有人' : '无人')
          .fontSize(14).fontColor('#111827').width(60).textAlign(TextAlign.Center)
      } else {
        TextInput({ text: `${c.value}` })
          .type(InputType.Number)
          .height(32).width(70).fontSize(14)
          .backgroundColor('#F9FAFB')
          .onChange((v: string) => {
            const next: Condition[] = this.conditions.map((item: Condition): Condition =>
              new Condition(item.field, item.op, item.value));
            const parsed: number = parseInt(v, 10);
            next[index].value = isNaN(parsed) ? 0 : parsed;
            this.conditions = next;
          })
      }
      Blank()
      if (this.conditions.length > 1) {
        Button('✕')
          .height(28).width(28).fontSize(12).padding(0)
          .backgroundColor('#FEF2F2').fontColor('#DC2626')
          .onClick(() => {
            const next: Condition[] = [];
            for (let i = 0; i < this.conditions.length; i++) {
              if (i !== index) {
                next.push(this.conditions[i]);
              }
            }
            this.conditions = next;
          })
      }
    }
    .width('100%')
    .padding({ top: 8, bottom: 8 })
  }

  @Builder
  actionRow(a: RuleAction, index: number) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text('控制').fontSize(13).fontColor('#6B7280').width(30)
        Button(this.deviceNameOf(a.deviceId))
          .height(32).fontSize(12).padding({ left: 10, right: 10 })
          .backgroundColor('#EFF6FF').fontColor('#2563EB')
          .onClick(() => {
            this.cycleDevice(index);
          })
        Text(a.power ? '开启' : '关闭')
          .fontSize(13).fontColor(a.power ? '#059669' : '#9CA3AF')
        Blank()
        Toggle({ type: ToggleType.Switch, isOn: a.power })
          .selectedColor('#2563EB')
          .onChange((isOn: boolean) => {
            const next: RuleAction[] = this.actions.map((item: RuleAction): RuleAction =>
              new RuleAction(item.deviceId, item.power, item.level));
            next[index].power = isOn;
            this.actions = next;
          })
        if (this.actions.length > 1) {
          Button('✕')
            .height(28).width(28).fontSize(12).padding(0)
            .backgroundColor('#FEF2F2').fontColor('#DC2626')
            .onClick(() => {
              const next: RuleAction[] = [];
              for (let i = 0; i < this.actions.length; i++) {
                if (i !== index) {
                  next.push(this.actions[i]);
                }
              }
              this.actions = next;
            })
        }
      }.width('100%')

      Row({ space: 8 }) {
        Text('档位').fontSize(12).fontColor('#9CA3AF').width(30)
        Slider({ value: a.level, min: 0, max: 100, step: 10 })
          .layoutWeight(1)
          .enabled(a.power)
          .onChange((v: number) => {
            const next: RuleAction[] = this.actions.map((item: RuleAction): RuleAction =>
              new RuleAction(item.deviceId, item.power, item.level));
            next[index].level = Math.round(v);
            this.actions = next;
          })
        Text(`${a.level}%`).fontSize(12).fontColor('#374151').width(42).textAlign(TextAlign.End)
      }.width('100%').padding({ left: 38 })
    }
    .width('100%')
  }

  build() {
    Column() {
      Row() {
        Button('返回')
          .height(30).fontSize(13).backgroundColor('#1D4ED8').fontColor(Color.White)
          .onClick(() => {
            router.back();
          })
        Text(this.isNew ? '新增联动规则' : '编辑联动规则')
          .fontSize(18).fontWeight(FontWeight.Bold).fontColor(Color.White).layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('　　').fontSize(13)
      }
      .width('100%').padding({ left: 12, right: 12, top: 12, bottom: 12 })
      .backgroundColor('#1D4ED8')

      Scroll() {
        Column({ space: 14 }) {
          Column({ space: 8 }) {
            Text('规则名称').fontSize(13).fontColor('#6B7280').width('100%')
            TextInput({ text: this.ruleName, placeholder: '例如：高温启动制冷' })
              .height(40).fontSize(15)
              .onChange((v: string) => {
                this.ruleName = v;
              })
          }
          .padding(14).backgroundColor(Color.White).borderRadius(14).width('100%')

          Column({ space: 6 }) {
            Row() {
              Text('执行优先级').fontSize(13).fontColor('#6B7280')
              Blank()
              Text(`P${this.priority}`)
                .fontSize(13).fontColor(Color.White)
                .backgroundColor('#2563EB').borderRadius(4)
                .padding({ left: 8, right: 8, top: 2, bottom: 2 })
            }.width('100%')
            Slider({ value: this.priority, min: 1, max: 10, step: 1 })
              .width('100%')
              .onChange((v: number) => {
                this.priority = Math.round(v);
              })
            Text('数值越大优先级越高，冲突时优先执行。').fontSize(11).fontColor('#9CA3AF').width('100%')
          }
          .padding(14).backgroundColor(Color.White).borderRadius(14).width('100%')

          Column({ space: 4 }) {
            Row() {
              Text('触发条件（全部满足才触发）').fontSize(13).fontColor('#6B7280')
              Blank()
              if (this.conditions.length < 3) {
                Button('＋ 条件')
                  .height(26).fontSize(11)
                  .backgroundColor('#EFF6FF').fontColor('#2563EB')
                  .onClick(() => {
                    this.conditions.push(new Condition(EnvField.PRESENCE, '==', 1));
                    this.conditions = this.conditions.map((c: Condition): Condition =>
                      new Condition(c.field, c.op, c.value));
                  })
              }
            }.width('100%')
            ForEach(this.conditions, (c: Condition, index: number) => {
              this.conditionRow(c, index)
            }, (c: Condition, index: number) => `${index}_${c.field}_${c.op}_${c.value}`)
          }
          .padding(14).backgroundColor(Color.White).borderRadius(14).width('100%')

          Column({ space: 8 }) {
            Row() {
              Text('执行动作').fontSize(13).fontColor('#6B7280')
              Blank()
              Button('＋ 动作')
                .height(26).fontSize(11)
                .backgroundColor('#EFF6FF').fontColor('#2563EB')
                .onClick(() => {
                  this.actions.push(new RuleAction(this.deviceIdAt(0), true, 60));
                  this.actions = this.actions.map((a: RuleAction): RuleAction =>
                    new RuleAction(a.deviceId, a.power, a.level));
                })
            }.width('100%')
            ForEach(this.actions, (a: RuleAction, index: number) => {
              this.actionRow(a, index)
            }, (a: RuleAction, index: number) => `${index}_${a.deviceId}_${a.power}_${a.level}`)

            Row() {
              Text('启用此规则').fontSize(14).fontColor('#374151')
              Blank()
              Toggle({ type: ToggleType.Switch, isOn: this.ruleEnabled })
                .selectedColor('#2563EB')
                .onChange((isOn: boolean) => {
                  this.ruleEnabled = isOn;
                })
            }.width('100%').padding({ top: 6 })
          }
          .padding(14).backgroundColor(Color.White).borderRadius(14).width('100%')

          if (this.tip.length > 0) {
            Text(this.tip).fontSize(13).fontColor('#DC2626').width('100%')
          }

          Button('保存规则')
            .width('100%').height(46).fontSize(16).fontWeight(FontWeight.Medium)
            .backgroundColor('#2563EB')
            .onClick(() => {
              this.save();
            })

          if (!this.isNew) {
            Button('删除此规则')
              .width('100%').height(42).fontSize(14)
              .backgroundColor('#FEF2F2').fontColor('#DC2626')
              .onClick(() => {
                this.removeRule();
              })
          }
        }
        .padding(16).width('100%')
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%').height('100%')
    .backgroundColor('#F2F4F7')
  }
}
