-- init.sql
-- Script de inicialización para la base de datos de automatización

-- Tabla de técnicos
CREATE TABLE IF NOT EXISTS tecnicos (
    telegram_id BIGINT PRIMARY KEY,
    nombre VARCHAR(255) NOT NULL,
    estado_sesion VARCHAR(100),
    datos_temporales JSONB
);

-- Tabla de instalaciones
CREATE TABLE IF NOT EXISTS instalaciones (
    id SERIAL PRIMARY KEY,
    telegram_id BIGINT,
    cliente VARCHAR(255) NOT NULL,
    patente_vehiculo VARCHAR(50),
    modelo_gps VARCHAR(100),
    resumen_ia TEXT,
    fotos_urls TEXT[], -- Array de URLs de fotos
    fecha_registro TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_tecnico FOREIGN KEY (telegram_id) REFERENCES tecnicos(telegram_id) ON DELETE SET NULL
);
