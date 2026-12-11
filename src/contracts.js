// Fail before starting a partially connected game. Values are read after installers run.
export function assertConnections(actual) {
  const required = [
  "init",
  "tick",
  "simStep",
  "draw",
  "updateScene",
  "doAct",
  "mapSvg",
  "tourSave",
  "tourLoad",
  "startMove",
  "startRotation",
  "impact",
  "mwCombatStep",
  "mwRestStep",
  "mwReconPlanStep",
  "mwGrenadeStep",
  "companyOverviewMarkup",
  "mwCanSee",
  "mwCanTarget"
];
  const missing = required.filter(name => typeof actual[name] !== 'function');
  const unknown = Object.keys(actual).filter(name => !required.includes(name));
  if (missing.length || unknown.length) throw new Error('Mud & Wire module connections: missing ' + (missing.join(', ') || 'none') + '; unknown ' + (unknown.join(', ') || 'none'));
}
