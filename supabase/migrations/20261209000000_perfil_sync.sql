-- Sincronización PERFIL → PAZ Y SALVO (2026-12-09)
-- Decisión del usuario: Paz y Salvo se alimenta del perfil sociodemográfico (Excel de SST) dos veces al día y a mano desde Proyectarte Documentos.
-- Quien lo hace es la acción `sync_perfil` de la Edge Function ps-api (clave propia x-perfil-sync-key / secreto PERFIL_SYNC_KEY). Esta migración solo crea sus tablas:
--   ps_perfil_sync_config   modo de trabajo: INFORME (por defecto: solo anota diferencias) · ESCRITURA (aplica lo automático) · PAUSADO
--   ps_perfil_sync_corridas una fila por corrida (cuándo, desde dónde, cuántas personas, resumen)
--   ps_perfil_sync_cambios  cada diferencia detectada y lo que pasó con ella (valor anterior para poder deshacer)
-- Solo toca datos de Paz y Salvo. NUNCA borra a nadie (lo máximo es desactivar a quien el perfil da por retirado, y solo si no le falta ningún paz y salvo).
-- La tabla vieja ps_zaiko_sync (réplica Zaiko → Paz y Salvo de DT-062 S4) NO se toca aquí: se apaga desde Zaiko cuando esta sincronización pase a ESCRITURA.

CREATE TABLE IF NOT EXISTS public.ps_perfil_sync_config (
  id             integer PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  modo           text NOT NULL DEFAULT 'INFORME' CHECK (modo IN ('INFORME', 'ESCRITURA', 'PAUSADO')),
  actualizado_en timestamptz NOT NULL DEFAULT now()
);
INSERT INTO public.ps_perfil_sync_config (id, modo) VALUES (1, 'INFORME') ON CONFLICT (id) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.ps_perfil_sync_corridas (
  id           bigserial PRIMARY KEY,
  ejecutada_en timestamptz NOT NULL DEFAULT now(),
  modo         text NOT NULL,
  origen       text,
  recibidas    integer,
  ok           boolean NOT NULL DEFAULT true,
  mensaje      text,
  resumen      jsonb
);

CREATE TABLE IF NOT EXISTS public.ps_perfil_sync_cambios (
  id               bigserial PRIMARY KEY,
  id_corrida       bigint REFERENCES public.ps_perfil_sync_corridas(id) ON DELETE SET NULL,
  visto_en_corrida bigint,
  aplicada_corrida bigint,
  detectado_en     timestamptz NOT NULL DEFAULT now(),
  cedula           text NOT NULL,
  colaborador_id   uuid,
  nombre           text,
  tipo             text NOT NULL,   -- ALTA · TIPO · NIVEL · EXTRA · MATERIA · NOMBRE · CORREO_ADMIN · DESACTIVADA · REACTIVADA · EN_TRAMITE · SOLO_PS
  campo            text NOT NULL DEFAULT '',
  valor_ps         text,
  valor_perfil     text,
  datos            jsonb,
  antes            jsonb,           -- lo que había antes de aplicar (para deshacer)
  estado           text NOT NULL DEFAULT 'PENDIENTE',   -- PENDIENTE · AUTO · APLICADA · IGNORADA · RESUELTA · REVERTIDA · INFO
  resuelto_en      timestamptz,
  resuelto_por     text,
  nota             text
);
CREATE UNIQUE INDEX IF NOT EXISTS ps_perfil_sync_cambios_pend_uq ON public.ps_perfil_sync_cambios (cedula, tipo, campo) WHERE estado IN ('PENDIENTE', 'INFO');
CREATE INDEX IF NOT EXISTS ps_perfil_sync_cambios_ign_ix ON public.ps_perfil_sync_cambios (cedula, tipo, campo, valor_perfil) WHERE estado = 'IGNORADA';

-- Solo la Edge Function (service_role) las toca: RLS activa, sin políticas, y sin permisos para anon ni authenticated.
ALTER TABLE public.ps_perfil_sync_config   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ps_perfil_sync_corridas ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ps_perfil_sync_cambios  ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.ps_perfil_sync_config, public.ps_perfil_sync_corridas, public.ps_perfil_sync_cambios FROM PUBLIC, anon, authenticated;
REVOKE ALL ON SEQUENCE public.ps_perfil_sync_corridas_id_seq, public.ps_perfil_sync_cambios_id_seq FROM PUBLIC, anon, authenticated;
