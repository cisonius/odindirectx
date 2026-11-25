package game

basicAttack::proc(attacker: ^Character, enemy: ^Character){
    damage := attacker.atk * (2600.0 / (enemy.def + 2600.0))
    damage = max(damage, attacker.atk * 0.3)
    enemy.hp -= damage
}