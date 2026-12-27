/**
 * 智能宿舍联动实验室 —— 核心数据模型
 * 所有模型均可序列化为 JSON，供 Preferences 持久化与单元测试复用。
 */

/** 环境量字段名 */
export class EnvField {
  static readonly TEMPERATURE: string = 'temperature';
  static readonly LIGHT: string = 'light';
  static readonly PRESENCE: string = 'presence';

  static label(field: string): string {
    if (field === EnvField.TEMPERATURE) {
      return '温度(℃)';
    }
    if (field === EnvField.LIGHT) {
      return '光照(lux)';
    }
    if (field === EnvField.PRESENCE) {
      return '人体存在';
    }
    return field;
  }

  static unit(field: string): string {
    if (field === EnvField.TEMPERATURE) {
      return '℃';
    }
    if (field === EnvField.LIGHT) {
      return 'lux';
    }
    return '';
  }
}

/** 设备类型 */
export class DeviceType {
  static readonly AC: string = 'ac';
  static readonly LIGHT: string = 'light';
  static readonly CURTAIN: string = 'curtain';
  static readonly SOCKET: string = 'socket';

  static label(type: string): string {
    if (type === DeviceType.AC) {
      return '空调';
    }
    if (type === DeviceType.LIGHT) {
      return '照明';
    }
    if (type === DeviceType.CURTAIN) {
      return '窗帘';
    }
    if (type === DeviceType.SOCKET) {
      return '插座';
    }
    return type;
  }

  static icon(type: string): string {
    if (type === DeviceType.AC) {
      return '❄';
    }
    if (type === DeviceType.LIGHT) {
      return '💡';
    }
    if (type === DeviceType.CURTAIN) {
      return '🪟';
    }
    return '🔌';
  }
}

/** 规则条件（单个环境判定） */
export class Condition {
  field: string;
  op: string;
  value: number;

  constructor(field: string, op: string, value: number) {
    this.field = field;
    this.op = op;
    this.value = value;
  }

  text(): string {
    let valueText: string = `${this.value}`;
    if (this.field === EnvField.PRESENCE) {
      valueText = this.value > 0 ? '有人' : '无人';
    } else if (this.field === EnvField.TEMPERATURE) {
      valueText = `${this.value}℃`;
    } else if (this.field === EnvField.LIGHT) {
      valueText = `${this.value}lux`;
    }
    if (this.field === EnvField.PRESENCE) {
      return `人体 ${this.op === '==' ? '为' : this.op} ${valueText}`;
    }
    return `${EnvField.label(this.field)} ${this.op} ${valueText}`;
  }
}

/** 规则动作（对某个设备的一次控制） */
export class RuleAction {
  deviceId: string;
  power: boolean;
  level: number;

  constructor(deviceId: string, power: boolean, level: number) {
    this.deviceId = deviceId;
    this.power = power;
    this.level = level;
  }
}

/** 联动规则 */
export class Rule {
  id: string;
  name: string;
  enabled: boolean;
  priority: number;
  conditions: Condition[];
  actions: RuleAction[];

  constructor(id: string, name: string, priority: number, conditions: Condition[],
    actions: RuleAction[], enabled: boolean = true) {
    this.id = id;
    this.name = name;
    this.priority = priority;
    this.conditions = conditions;
    this.actions = actions;
    this.enabled = enabled;
  }

  conditionText(): string {
    if (this.conditions.length === 0) {
      return '（无条件）';
    }
    let out: string = '';
    for (let i = 0; i < this.conditions.length; i++) {
      if (i > 0) {
        out += ' 且 ';
      }
      out += this.conditions[i].text();
    }
    return out;
  }
}

/** 设备运行状态 */
export class DeviceState {
  id: string;
  name: string;
  type: string;
  power: boolean;
  level: number;

  constructor(id: string, name: string, type: string, power: boolean, level: number) {
    this.id = id;
    this.name = name;
    this.type = type;
    this.power = power;
    this.level = level;
  }

  statusText(): string {
    if (!this.power) {
      return '关闭';
    }
    if (this.type === DeviceType.CURTAIN) {
      return `已拉合 ${this.level}%`;
    }
    return `运行中 ${this.level}%`;
  }
}

/** 模拟环境数据（3 项可调） */
export class EnvState {
  temperature: number;
  light: number;
  presence: number;

  constructor(temperature: number = 26, light: number = 300, presence: number = 1) {
    this.temperature = temperature;
    this.light = light;
    this.presence = presence;
  }

  summary(): string {
    return `${this.temperature}℃ / ${this.light}lux / ${this.presence > 0 ? '有人' : '无人'}`;
  }
}

/** 规则引擎输出：一条待执行动作 */
export class PlanItem {
  ruleId: string;
  ruleName: string;
  priority: number;
  deviceId: string;
  deviceName: string;
  power: boolean;
  level: number;
  conditionText: string;
  order: number;
  conflict: boolean;

  constructor(ruleId: string, ruleName: string, priority: number, deviceId: string, deviceName: string,
    power: boolean, level: number, conditionText: string, order: number, conflict: boolean) {
    this.ruleId = ruleId;
    this.ruleName = ruleName;
    this.priority = priority;
    this.deviceId = deviceId;
    this.deviceName = deviceName;
    this.power = power;
    this.level = level;
    this.conditionText = conditionText;
    this.order = order;
    this.conflict = conflict;
  }

  actionText(): string {
    return `${this.deviceName} → ${this.power ? '开启' : '关闭'}${this.power ? `/${this.level}%` : ''}`;
  }
}

/** 执行日志 */
export class ExecLog {
  id: string;
  time: string;
  ruleName: string;
  conditionText: string;
  actionText: string;
  order: number;
  conflict: boolean;
  sceneName: string;

  constructor(id: string, time: string, ruleName: string, conditionText: string, actionText: string,
    order: number, conflict: boolean, sceneName: string = '手动模拟') {
    this.id = id;
    this.time = time;
    this.ruleName = ruleName;
    this.conditionText = conditionText;
    this.actionText = actionText;
    this.order = order;
    this.conflict = conflict;
    this.sceneName = sceneName;
  }
}

/** 场景演练预设 */
export class ScenePreset {
  name: string;
  desc: string;
  temperature: number;
  light: number;
  presence: number;

  constructor(name: string, desc: string, temperature: number, light: number, presence: number) {
    this.name = name;
    this.desc = desc;
    this.temperature = temperature;
    this.light = light;
    this.presence = presence;
  }
}

/** 默认设备表：4 类可控制设备 */
export function defaultDevices(): DeviceState[] {
  return [
    new DeviceState('dev_ac', '宿舍空调', DeviceType.AC, false, 0),
    new DeviceState('dev_light', '书桌照明', DeviceType.LIGHT, false, 0),
    new DeviceState('dev_curtain', '电动窗帘', DeviceType.CURTAIN, false, 0),
    new DeviceState('dev_socket', '智能插座', DeviceType.SOCKET, true, 100)
  ];
}

/** 默认规则表：4 条基础规则 + 1 条与 R1 冲突的低优先级规则 */
export function defaultRules(): Rule[] {
  return [
    new Rule('r1', '高温启动制冷', 5,
      [new Condition(EnvField.TEMPERATURE, '>=', 28)],
      [new RuleAction('dev_ac', true, 60)]),
    new Rule('r2', '有人且昏暗才开灯', 8,
      [new Condition(EnvField.PRESENCE, '==', 1), new Condition(EnvField.LIGHT, '<', 200)],
      [new RuleAction('dev_light', true, 80)]),
    new Rule('r3', '夜间自动拉窗帘', 6,
      [new Condition(EnvField.LIGHT, '<', 50)],
      [new RuleAction('dev_curtain', true, 100)]),
    new Rule('r4', '无人自动断电', 9,
      [new Condition(EnvField.PRESENCE, '==', 0)],
      [new RuleAction('dev_socket', false, 0), new RuleAction('dev_light', false, 0)]),
    new Rule('r5', '节能模式关空调', 3,
      [new Condition(EnvField.TEMPERATURE, '>=', 28)],
      [new RuleAction('dev_ac', false, 0)])
  ];
}

/** 场景演练预设：2 组环境场景 */
export function defaultScenes(): ScenePreset[] {
  return [
    new ScenePreset('夏夜入睡', '高温 + 低照度 + 有人在宿舍', 31, 80, 1),
    new ScenePreset('清晨起床', '适宜温度 + 强光照 + 有人', 24, 600, 1)
  ];
}
