import { Condition, DeviceState, EnvState, EnvField, ExecLog, PlanItem, Rule } from '../model/Models';

/**
 * 规则引擎：条件判定 → 命中筛选 → 优先级排序 → 冲突裁决 → 生成执行计划。
 * 纯逻辑实现，不依赖 UI 与持久化，便于本地单元测试。
 */
export class RuleEngine {

  /** 单个条件求值 */
  static matchCondition(env: EnvState, c: Condition): boolean {
    let actual: number = 0;
    if (c.field === EnvField.TEMPERATURE) {
      actual = env.temperature;
    } else if (c.field === EnvField.LIGHT) {
      actual = env.light;
    } else if (c.field === EnvField.PRESENCE) {
      actual = env.presence;
    } else {
      return false;
    }
    if (c.op === '>') {
      return actual > c.value;
    }
    if (c.op === '>=') {
      return actual >= c.value;
    }
    if (c.op === '<') {
      return actual < c.value;
    }
    if (c.op === '<=') {
      return actual <= c.value;
    }
    if (c.op === '==') {
      return actual === c.value;
    }
    return false;
  }

  /** 规则是否合法：必须启用、有 1~3 个条件、至少 1 个动作 */
  static isValid(rule: Rule): boolean {
    if (rule.conditions.length === 0 || rule.conditions.length > 3) {
      return false;
    }
    if (rule.actions.length === 0) {
      return false;
    }
    for (let i = 0; i < rule.actions.length; i++) {
      if (rule.actions[i].deviceId.length === 0) {
        return false;
      }
    }
    return true;
  }

  /** 规则命中：所有条件为“与”关系 */
  static ruleMatched(env: EnvState, rule: Rule): boolean {
    if (!rule.enabled || !RuleEngine.isValid(rule)) {
      return false;
    }
    for (let i = 0; i < rule.conditions.length; i++) {
      if (!RuleEngine.matchCondition(env, rule.conditions[i])) {
        return false;
      }
    }
    return true;
  }

  /**
   * 生成执行计划。
   * 排序规则：优先级高者先执行；优先级相同按规则 id 升序，保证结果确定可复现。
   * 冲突裁决：同一设备只保留优先级最高的一条动作，其余标记 conflict 并被丢弃。
   */
  static evaluate(rules: Rule[], devices: DeviceState[], env: EnvState): PlanItem[] {
    const hit: Rule[] = [];
    for (let i = 0; i < rules.length; i++) {
      if (RuleEngine.ruleMatched(env, rules[i])) {
        hit.push(rules[i]);
      }
    }
    hit.sort((a: Rule, b: Rule): number => {
      if (a.priority !== b.priority) {
        return b.priority - a.priority;
      }
      return a.id < b.id ? -1 : 1;
    });

    const plan: PlanItem[] = [];
    const claimed: Map<string, number> = new Map<string, number>();
    let order: number = 1;
    for (let i = 0; i < hit.length; i++) {
      const rule: Rule = hit[i];
      for (let j = 0; j < rule.actions.length; j++) {
        const action = rule.actions[j];
        let deviceName: string = action.deviceId;
        for (let k = 0; k < devices.length; k++) {
          if (devices[k].id === action.deviceId) {
            deviceName = devices[k].name;
          }
        }
        const item: PlanItem = new PlanItem(rule.id, rule.name, rule.priority, action.deviceId, deviceName,
          action.power, action.level, rule.conditionText(), order, claimed.has(action.deviceId));
        if (!claimed.has(action.deviceId)) {
          claimed.set(action.deviceId, rule.priority);
          order++;
        }
        plan.push(item);
      }
    }
    return plan;
  }

  /** 应用执行计划：只落盘未被冲突覆盖的动作，返回新的设备数组 */
  static apply(devices: DeviceState[], plan: PlanItem[]): DeviceState[] {
    const result: DeviceState[] = [];
    for (let i = 0; i < devices.length; i++) {
      const d: DeviceState = devices[i];
      result.push(new DeviceState(d.id, d.name, d.type, d.power, d.level));
    }
    for (let i = 0; i < plan.length; i++) {
      const item: PlanItem = plan[i];
      if (item.conflict) {
        continue;
      }
      for (let j = 0; j < result.length; j++) {
        if (result[j].id === item.deviceId) {
          result[j].power = item.power;
          result[j].level = item.power ? item.level : 0;
        }
      }
    }
    return result;
  }

  /** 把执行计划转为可展示日志 */
  static toLogs(plan: PlanItem[], time: string, sceneName: string): ExecLog[] {
    const logs: ExecLog[] = [];
    for (let i = 0; i < plan.length; i++) {
      const item: PlanItem = plan[i];
      let actionText: string = item.actionText();
      if (item.conflict) {
        actionText += '（被更高优先级规则覆盖）';
      }
      logs.push(new ExecLog(`${Date.now()}_${i}`, time, item.ruleName, item.conditionText,
        actionText, item.order, item.conflict, sceneName));
    }
    return logs;
  }

  /** 冲突设备清单（供页面提示） */
  static conflictDevices(plan: PlanItem[]): string[] {
    const names: string[] = [];
    for (let i = 0; i < plan.length; i++) {
      if (plan[i].conflict && !names.includes(plan[i].deviceName)) {
        names.push(plan[i].deviceName);
      }
    }
    return names;
  }
}
