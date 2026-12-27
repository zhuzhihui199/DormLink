import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { Condition, DeviceState, EnvState, ExecLog, Rule, RuleAction, ScenePreset } from '../model/Models';

const PREF_NAME: string = 'dormlink_store';
const KEY_STATE: string = 'dormlink_state_v1';

/** 应用整体状态（可持久化单元） */
export class AppState {
  devices: DeviceState[];
  rules: Rule[];
  logs: ExecLog[];
  env: EnvState;

  constructor(devices: DeviceState[], rules: Rule[], logs: ExecLog[], env: EnvState) {
    this.devices = devices;
    this.rules = rules;
    this.logs = logs;
    this.env = env;
  }
}

/** 原始 JSON 结构，仅用于反序列化取值 */
interface RawCondition {
  field: string;
  op: string;
  value: number;
}

interface RawAction {
  deviceId: string;
  power: boolean;
  level: number;
}

interface RawRule {
  id: string;
  name: string;
  enabled: boolean;
  priority: number;
  conditions: RawCondition[];
  actions: RawAction[];
}

interface RawDevice {
  id: string;
  name: string;
  type: string;
  power: boolean;
  level: number;
}

interface RawLog {
  id: string;
  time: string;
  ruleName: string;
  conditionText: string;
  actionText: string;
  order: number;
  conflict: boolean;
  sceneName: string;
}

interface RawEnv {
  temperature: number;
  light: number;
  presence: number;
}

interface RawState {
  devices: RawDevice[];
  rules: RawRule[];
  logs: RawLog[];
  env: RawEnv;
}

/**
 * Preferences 持久化封装。
 * JSON 只承载数据字段，读取后通过 revive 重建类实例，保证页面可调用方法。
 */
export class Store {
  private static instance: Store | null = null;
  private pref: preferences.Preferences | null = null;

  static getInstance(): Store {
    if (Store.instance === null) {
      Store.instance = new Store();
    }
    return Store.instance;
  }

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.pref !== null) {
      return;
    }
    const options: preferences.Options = { name: PREF_NAME };
    this.pref = await preferences.getPreferences(context, options);
  }

  get ready(): boolean {
    return this.pref !== null;
  }

  async save(state: AppState): Promise<boolean> {
    if (this.pref === null) {
      return false;
    }
    const payload: string = JSON.stringify({
      devices: state.devices,
      rules: state.rules,
      logs: state.logs,
      env: state.env
    });
    await this.pref.put(KEY_STATE, payload);
    await this.pref.flush();
    return true;
  }

  async load(): Promise<AppState | null> {
    if (this.pref === null) {
      return null;
    }
    const raw: string = await this.pref.get(KEY_STATE, '') as string;
    if (raw.length === 0) {
      return null;
    }
    try {
      const obj: RawState = JSON.parse(raw) as RawState;
      const devices: DeviceState[] = Store.reviveDevices(obj.devices);
      const rules: Rule[] = Store.reviveRules(obj.rules);
      const logs: ExecLog[] = Store.reviveLogs(obj.logs);
      const env: EnvState = Store.reviveEnv(obj.env);
      return new AppState(devices, rules, logs, env);
    } catch (err) {
      return null;
    }
  }

  private static reviveDevices(arr: RawDevice[]): DeviceState[] {
    const out: DeviceState[] = [];
    if (arr === undefined || arr === null) {
      return out;
    }
    for (let i = 0; i < arr.length; i++) {
      const d: RawDevice = arr[i];
      out.push(new DeviceState(d.id, d.name, d.type, d.power, d.level));
    }
    return out;
  }

  private static reviveRules(arr: RawRule[]): Rule[] {
    const out: Rule[] = [];
    if (arr === undefined || arr === null) {
      return out;
    }
    for (let i = 0; i < arr.length; i++) {
      const r: RawRule = arr[i];
      const conditions: Condition[] = [];
      for (let j = 0; j < r.conditions.length; j++) {
        const c: RawCondition = r.conditions[j];
        conditions.push(new Condition(c.field, c.op, c.value));
      }
      const actions: RuleAction[] = [];
      for (let k = 0; k < r.actions.length; k++) {
        const a: RawAction = r.actions[k];
        actions.push(new RuleAction(a.deviceId, a.power, a.level));
      }
      out.push(new Rule(r.id, r.name, r.priority, conditions, actions, r.enabled));
    }
    return out;
  }

  private static reviveLogs(arr: RawLog[]): ExecLog[] {
    const out: ExecLog[] = [];
    if (arr === undefined || arr === null) {
      return out;
    }
    for (let i = 0; i < arr.length; i++) {
      const l: RawLog = arr[i];
      out.push(new ExecLog(l.id, l.time, l.ruleName, l.conditionText, l.actionText, l.order, l.conflict,
        l.sceneName));
    }
    return out;
  }

  private static reviveEnv(e: RawEnv): EnvState {
    if (e === undefined || e === null) {
      return new EnvState();
    }
    return new EnvState(e.temperature, e.light, e.presence);
  }
}

/** 场景预设不落盘，作为内置演练模板 */
export function scenePresets(): ScenePreset[] {
  return [
    new ScenePreset('夏夜入睡', '31℃ 高温 / 80lux 低照度 / 宿舍有人', 31, 80, 1),
    new ScenePreset('清晨起床', '24℃ 适宜 / 600lux 强光 / 宿舍有人', 24, 600, 1)
  ];
}
