// models/Command.ets
export interface CommandResult {
  success: boolean
  energyChange: number
  mentalDamage: number
  obedienceChange: number
  dialogue: string
  scenarioId: string
  sideEffects: string[]
}
