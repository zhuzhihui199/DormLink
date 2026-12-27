import { describe, it, expect } from '@ohos/hypium';
import { Condition, defaultDevices, defaultRules, DeviceState, EnvField, EnvState, Rule, RuleAction } from '../main/ets/model/Models';
import { RuleEngine } from '../main/ets/service/RuleEngine';

export default function ruleEngineTest() {
  describe('ruleEngineTest', () => {

    // 用例1 正常：环境命中高温规则，空调被开启并写入制冷档位
    it('normal_highTemperature_turnsOnAc', 0, () => {
      const env: EnvState = new EnvState(31, 80, 1);
      const plan = RuleEngine.evaluate(defaultRules(), defaultDevices(), env);
      let acOn: boolean = false;
      for (let i = 0; i < plan.length; i++) {
        if (plan[i].deviceId === 'dev_ac' && !plan[i].conflict && plan[i].power) {
          acOn = true;
        }
      }
      expect(acOn).assertTrue();
    });

    // 用例2 正常：双条件规则必须两个条件同时满足才亮灯
    it('normal_twoConditions_lightOnlyWhenDarkAndPresent', 0, () => {
      const rules: Rule[] = defaultRules();
      const darkEnv: EnvState = new EnvState(22, 100, 1);
      const brightEnv: EnvState = new EnvState(22, 600, 1);
      const darkPlan = RuleEngine.evaluate(rules, defaultDevices(), darkEnv);
      const brightPlan = RuleEngine.evaluate(rules, defaultDevices(), brightEnv);
      let darkHit: boolean = false;
      for (let i = 0; i < darkPlan.length; i++) {
        if (darkPlan[i].ruleId === 'r2') {
          darkHit = true;
        }
      }
      let brightHit: boolean = false;
      for (let i = 0; i < brightPlan.length; i++) {
        if (brightPlan[i].ruleId === 'r2') {
          brightHit = true;
        }
      }
      expect(darkHit).assertTrue();
      expect(brightHit).assertFalse();
    });

    // 用例3 边界：温度恰好等于阈值 28，">=" 应判定为触发
    it('boundary_temperatureEqualsThreshold_triggers', 0, () => {
      const env: EnvState = new EnvState(28, 500, 1);
      const cond: Condition = new Condition(EnvField.TEMPERATURE, '>=', 28);
      expect(RuleEngine.matchCondition(env, cond)).assertTrue();
      const condGt: Condition = new Condition(EnvField.TEMPERATURE, '>', 28);
      expect(RuleEngine.matchCondition(env, condGt)).assertFalse();
    });

    // 用例4 边界：光照恰好 200，严格小于条件不应触发
    it('boundary_lightEquals200_notTriggered', 0, () => {
      const env: EnvState = new EnvState(22, 200, 1);
      const cond: Condition = new Condition(EnvField.LIGHT, '<', 200);
      expect(RuleEngine.matchCondition(env, cond)).assertFalse();
      const env199: EnvState = new EnvState(22, 199, 1);
      expect(RuleEngine.matchCondition(env199, cond)).assertTrue();
    });

    // 用例5 异常：非法规则（无条件 / 无动作 / 未知字段）不参与执行且不抛异常
    it('exception_invalidRules_areIgnored', 0, () => {
      const badRules: Rule[] = [];
      badRules.push(new Rule('bad1', '无条件规则', 5, [], [new RuleAction('dev_ac', true, 60)]));
      badRules.push(new Rule('bad2', '无动作规则', 5,
        [new Condition(EnvField.TEMPERATURE, '>=', 20)], []));
      badRules.push(new Rule('bad3', '未知字段规则', 5,
        [new Condition('humidity', '>=', 20)], [new RuleAction('dev_ac', true, 60)]));
      const env: EnvState = new EnvState(30, 100, 1);
      const plan = RuleEngine.evaluate(badRules, defaultDevices(), env);
      expect(plan.length).assertEqual(0);
    });

    // 用例6 冲突：同一设备被两条规则控制，高优先级动作生效，低优先级标记 conflict
    it('conflict_higherPriorityWins', 0, () => {
      const rules: Rule[] = [];
      rules.push(new Rule('low', '低优先级开空调', 2,
        [new Condition(EnvField.TEMPERATURE, '>=', 28)], [new RuleAction('dev_ac', true, 50)]));
      rules.push(new Rule('high', '高优先级关空调', 9,
        [new Condition(EnvField.TEMPERATURE, '>=', 28)], [new RuleAction('dev_ac', false, 0)]));
      const env: EnvState = new EnvState(30, 100, 1);
      const devices: DeviceState[] = defaultDevices();
      const plan = RuleEngine.evaluate(rules, devices, env);
      expect(plan.length).assertEqual(2);
      let highFirst: boolean = plan[0].ruleId === 'high' && plan[0].order === 1 && !plan[0].conflict;
      let lowConflict: boolean = plan[1].ruleId === 'low' && plan[1].conflict;
      expect(highFirst).assertTrue();
      expect(lowConflict).assertTrue();

      const applied: DeviceState[] = RuleEngine.apply(devices, plan);
      let acPower: boolean = true;
      for (let i = 0; i < applied.length; i++) {
        if (applied[i].id === 'dev_ac') {
          acPower = applied[i].power;
        }
      }
      expect(acPower).assertFalse();
      const conflicts: string[] = RuleEngine.conflictDevices(plan);
      expect(conflicts.length).assertEqual(1);
      expect(conflicts[0]).assertEqual('宿舍空调');
    });

    // 用例7 顺序：执行序号按优先级从高到低连续递增
    it('order_followsPriorityDescending', 0, () => {
      const env: EnvState = new EnvState(31, 80, 1);
      const plan = RuleEngine.evaluate(defaultRules(), defaultDevices(), env);
      expect(plan[0].ruleId).assertEqual('r2');
      let increasing: boolean = true;
      for (let i = 1; i < plan.length; i++) {
        if (plan[i].order < plan[i - 1].order) {
          increasing = false;
        }
      }
      expect(increasing).assertTrue();
    });
  });
}
