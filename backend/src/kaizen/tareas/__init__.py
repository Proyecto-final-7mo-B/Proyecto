"""Tareas programadas de Kaizen (contrato §6.12): `python -m kaizen.tareas <tarea>`.

Corren en nodo1 con temporizadores de systemd (`kaizen-tarea-<tarea>.timer`) y el rol
`kaizen_tareas`, que solo puede ejecutar estos procedimientos y no lee ninguna tabla. Horas en UTC.

| Tarea | Cuándo | Qué llama |
|---|---|---|
| `escalera` | Diario 08:00 | `sp_generar_sugerencias`: micro-pasos de la Escalera v2 |
| `limpieza` | Diario 08:30 | `sp_limpiar_expirados`: sesiones y tokens de recuperación vencidos |
| `logros` | Lunes 08:15 | `sp_otorgar_logros_semanales`: "Semana OMS" y "Ritmo ideal" |
| `verificar-rachas` | Domingos 09:00 | `sp_reconstruir_rachas`: debe dar 0; si no, falla |
| `particiones` | Día 25, 09:30 | `sp_crear_particion_bitacora` de los 2 meses siguientes |
"""
