# Complemento ragdoll para Chrono (opcional)

Esta carpeta es un complemento agregado por YoanDkGnz. No modifica nada de Chrono: la libreria, su secuencia y su configuracion quedan intactas.

## Para que sirve
Si tu juego de disparo usa ragdolls (el cuerpo cae flojo como muneco de trapo al morir o al ser tumbado), Chrono necesita un ajuste aparte para que el cuerpo no flote ni quede colgando. El autor de Chrono, Parihsz, publico un ejemplo de ragdoll compatible:

https://gist.github.com/Parihsz/4eaf5f5d91cd084a3c06e6b1bb088c08

## Ojo antes de usarlo
- Es para personajes R6 (Torso, brazos y piernas de una pieza).
- El ejemplo pide un modulo hijo llamado RigTypes que no viene en el gist; hay que conseguir esa pieza para que funcione completo.
- Si tu juego es R15 o los personajes mueren desarmandose en piezas, no necesitas este complemento.

## Uso basico de Chrono (recordatorio)
La configuracion de Chrono se toca ANTES de arrancarlo. Arranque igual en servidor y cliente:

```lua
local ReplicatedStorage = game:GetService("ReplicatedStorage")
require(ReplicatedStorage.Packages.chrono).Start()
```
