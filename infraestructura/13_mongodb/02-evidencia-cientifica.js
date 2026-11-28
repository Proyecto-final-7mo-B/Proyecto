// Kaizen · MongoDB: cambios del 27-nov-2026 (respaldo científico). Idempotente: se puede correr varias veces.
// Vive en /opt/kaizen-homelab/config/mongo/ (carpeta de inicialización del contenedor): en una base nueva corre
// solo después de 01-usuarios.js. En la base que ya existe se aplicó a mano (ver README, "Cambios del 27-nov").
// No contiene contraseñas.
// IA: asistido (Claude). Revisión: Jael Contreras.
db = db.getSiblingDB("kaizen_analitica");

const crear = (nombre, opciones) => {
    if (!db.getCollectionNames().includes(nombre)) {
        db.createCollection(nombre, opciones || {});
        print("creada: " + nombre);
    } else if (opciones && opciones.validator) {
        db.runCommand({ collMod: nombre, validator: opciones.validator, validationLevel: "moderate" });
        print("validador actualizado: " + nombre);
    }
};

// Copia de solo lectura de referencia_cientifica (la carga el ETL): los reportes y el Laboratorio citan la fuente
crear("referencias", {
    validator: { $jsonSchema: {
        bsonType: "object",
        required: ["_id", "categoria_clave", "periodo", "unidad_base", "optimo_desde", "optimo_hasta", "cita",
                   "fuentes", "confianza"],
        properties: {
            _id: { bsonType: "string", description: "clave de la subcategoría" },
            categoria_clave: { bsonType: "string" },
            periodo: { enum: ["dia", "semana"] },
            confianza: { enum: ["alta", "media", "baja"] },
            fuentes: { bsonType: "string", pattern: "^F[0-9]{2}(, F[0-9]{2})*$" }
        } } },
    validationLevel: "moderate"
});
// Las crea el ETL; se dejan listas para que la API (solo lectura) no falle si aún no corrió
crear("indicadores");          // _id: I1 … I8
crear("etl_control");          // marca de la última extracción

// Índices para las consultas nuevas: por subcategoría y por zona de la evidencia (indicador I7) y por región
db.resumen_diario.createIndex({ "habitos.subcategoria_clave": 1, fecha: 1 }, { name: "ix_subcategoria_fecha" });
db.resumen_diario.createIndex({ "habitos.zona_evidencia": 1, fecha: 1 }, { name: "ix_zona_fecha" });
db.resumen_diario.createIndex({ region: 1, fecha: 1 }, { name: "ix_region_fecha" });
db.perspectivas_semanales.createIndex({ "perspectivas.tipo": 1, semana: 1 }, { name: "ix_tipo_semana" });

printjson({
    colecciones: db.getCollectionNames().sort(),
    indices_resumen_diario: db.resumen_diario.getIndexes().map((i) => i.name),
    indices_perspectivas: db.perspectivas_semanales.getIndexes().map((i) => i.name),
    indices_referencias: db.referencias.getIndexes().map((i) => i.name)
});
