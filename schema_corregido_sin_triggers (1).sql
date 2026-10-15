-- schema.sql · Sistema híbrido relacional-vectorial para una cafetería
-- NOTA: script no ejecutado todavía; validarlo en el entorno elegido (PostgreSQL + pgvector).
CREATE EXTENSION IF NOT EXISTS vector;

-- ===== Tablas relacionales =====
CREATE TABLE empleado (
  id_empleado    SERIAL PRIMARY KEY,
  nombre         VARCHAR(100) NOT NULL,
  email          VARCHAR(150) NOT NULL UNIQUE,
  cargo          VARCHAR(50)  NOT NULL CHECK (cargo IN ('cajero','administrador','barista')),
  fecha_ingreso  DATE NOT NULL
);

CREATE TABLE cliente (
  id_cliente     SERIAL PRIMARY KEY,
  nombre         VARCHAR(100) NOT NULL,
  email          VARCHAR(150) UNIQUE,     -- opcional; unico si se registra
  telefono       VARCHAR(20),
  preferencias   TEXT
);

CREATE TABLE categoria (
  id_categoria   SERIAL PRIMARY KEY,
  nombre         VARCHAR(80) NOT NULL UNIQUE,
  descripcion    TEXT
);

CREATE TABLE producto (
  id_producto    SERIAL PRIMARY KEY,
  id_categoria   INT NOT NULL REFERENCES categoria(id_categoria),
  nombre         VARCHAR(120) NOT NULL,
  descripcion    TEXT,
  precio         NUMERIC(12,2) NOT NULL CHECK (precio > 0),
  costo          NUMERIC(12,2) NOT NULL CHECK (costo >= 0)
);

CREATE TABLE imagen (
  id_img         SERIAL PRIMARY KEY,
  id_producto    INT NOT NULL REFERENCES producto(id_producto) ON DELETE CASCADE,
  url_imagen     TEXT NOT NULL,
  descripcion    TEXT
);

CREATE TABLE ingrediente (
  id_ingrediente      SERIAL PRIMARY KEY,
  nombre              VARCHAR(100) NOT NULL,
  descripcion         TEXT,
  unidad_medida       VARCHAR(20) NOT NULL,
  costo_unitario      NUMERIC(12,2) NOT NULL CHECK (costo_unitario >= 0),
  stock_ingrediente NUMERIC(12,3) NOT NULL DEFAULT 0
    CHECK (stock_ingrediente >= 0)       -- rechaza la venta si falta ingrediente
);

-- Relación N:M Producto-Ingrediente
CREATE TABLE producto_ingrediente (
  id_producto    INT NOT NULL REFERENCES producto(id_producto) ON DELETE CASCADE,
  id_ingrediente INT NOT NULL REFERENCES ingrediente(id_ingrediente),
  cantidad       NUMERIC(10,3) NOT NULL CHECK (cantidad > 0),  -- por unidad de producto
  PRIMARY KEY (id_producto, id_ingrediente)
);

CREATE TABLE proveedor (
  id_proveedor   SERIAL PRIMARY KEY,
  nombre         VARCHAR(120) NOT NULL,
  telefono       VARCHAR(20),
  email          VARCHAR(150),
  direccion      VARCHAR(200)
);

-- Relación N:M Proveedor-Ingrediente
CREATE TABLE proveedor_ingrediente (
  id_proveedor   INT NOT NULL REFERENCES proveedor(id_proveedor) ON DELETE CASCADE,
  id_ingrediente INT NOT NULL REFERENCES ingrediente(id_ingrediente) ON DELETE CASCADE,
  precio         NUMERIC(12,2) NOT NULL CHECK (precio >= 0),
  tiempo_entrega INT CHECK (tiempo_entrega >= 0),  -- unidad (días u horas): pendiente de definir
  PRIMARY KEY (id_proveedor, id_ingrediente)
);

CREATE TABLE compra (
  id_compra      SERIAL PRIMARY KEY,
  id_cliente     INT NOT NULL REFERENCES cliente(id_cliente),
  id_empleado    INT NOT NULL REFERENCES empleado(id_empleado),
  fecha          TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  metodo_pago    VARCHAR(30) NOT NULL CHECK (metodo_pago IN ('efectivo','transferencia','tarjeta'))
);

-- Relación N:M Compra-Producto
CREATE TABLE detalle_compra (
  id_detalle      SERIAL PRIMARY KEY,
  id_compra       INT NOT NULL REFERENCES compra(id_compra) ON DELETE CASCADE,
  id_producto     INT NOT NULL REFERENCES producto(id_producto),
  cantidad        INT NOT NULL CHECK (cantidad > 0),             -- unidades del producto
  precio_unitario NUMERIC(12,2) NOT NULL CHECK (precio_unitario > 0)
);

CREATE TABLE resena (
  id_resena      SERIAL PRIMARY KEY,
  id_cliente     INT NOT NULL REFERENCES cliente(id_cliente),
  id_producto    INT NOT NULL REFERENCES producto(id_producto),
  calificacion   SMALLINT NOT NULL CHECK (calificacion BETWEEN 1 AND 5),
  comentario     TEXT,
  fecha          TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE consulta (
  id_consulta     SERIAL PRIMARY KEY,
  id_empleado     INT NOT NULL REFERENCES empleado(id_empleado),
  texto_pregunta  TEXT,
  imagen_consulta TEXT,                   -- ruta de la imagen de consulta
  fecha           TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CHECK (texto_pregunta IS NOT NULL OR imagen_consulta IS NOT NULL)
);

-- Entidad asociativa: Consulta - (Producto | Imagen)
CREATE TABLE resultado_consulta (
  id_resultado    SERIAL PRIMARY KEY,
  id_consulta     INT NOT NULL REFERENCES consulta(id_consulta) ON DELETE CASCADE,
  id_producto     INT REFERENCES producto(id_producto),
  id_img          INT REFERENCES imagen(id_img),
  score_similitud FLOAT CHECK (score_similitud BETWEEN -1 AND 1),  -- similitud coseno
  CHECK (num_nonnulls(id_producto, id_img) = 1)
);

CREATE TABLE evaluacion (
  id_evaluacion    SERIAL PRIMARY KEY,
  id_consulta      INT NOT NULL UNIQUE REFERENCES consulta(id_consulta) ON DELETE CASCADE,
  faithfulness     FLOAT CHECK (faithfulness BETWEEN 0 AND 1),
  answer_relevancy FLOAT CHECK (answer_relevancy BETWEEN 0 AND 1),
  context_recall   FLOAT CHECK (context_recall BETWEEN 0 AND 1),
  modelo_eval      VARCHAR(100),
  fecha            TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- ===== Tablas con soporte vectorial =====
CREATE TABLE embeddings_texto (
  id_embedding        SERIAL PRIMARY KEY,
  id_producto         INT REFERENCES producto(id_producto)   ON DELETE CASCADE,
  id_resena           INT REFERENCES resena(id_resena)       ON DELETE CASCADE,
  id_cliente          INT REFERENCES cliente(id_cliente)     ON DELETE CASCADE,
  id_categoria        INT REFERENCES categoria(id_categoria) ON DELETE CASCADE,
  chunk_id            INT NOT NULL,
  estrategia_chunking VARCHAR(20) NOT NULL
    CHECK (estrategia_chunking IN ('fixed-size','sentence-aware','semantic')),
  chunk_texto         TEXT NOT NULL,
  vector_embedding    VECTOR(384) NOT NULL,
  modelo              VARCHAR(100) NOT NULL,
  CHECK (num_nonnulls(id_producto, id_resena, id_cliente, id_categoria) = 1)
);

CREATE TABLE embeddings_imagen (
  id_embedding     SERIAL PRIMARY KEY,
  id_img           INT NOT NULL REFERENCES imagen(id_img) ON DELETE CASCADE,
  campo_origen     VARCHAR(20) NOT NULL CHECK (campo_origen IN ('imagen','descripcion')),
  vector_embedding VECTOR(512) NOT NULL,
  modelo           VARCHAR(100) NOT NULL,
  UNIQUE (id_img, campo_origen)
);

CREATE TABLE query_embeddings (
  id_qemb       SERIAL PRIMARY KEY,
  id_consulta   INT NOT NULL UNIQUE REFERENCES consulta(id_consulta) ON DELETE CASCADE,
  vector_texto  VECTOR(384),              -- MiniLM: texto -> texto
  vector_clip   VECTOR(512),              -- CLIP: texto -> imagen, imagen -> imagen
  modelo_texto  VARCHAR(100),
  modelo_clip   VARCHAR(100),
  CHECK (vector_texto IS NOT NULL OR vector_clip IS NOT NULL)
);

-- ===== Índices vectoriales (distancia coseno) =====
CREATE INDEX ON embeddings_texto  USING hnsw (vector_embedding vector_cosine_ops);
CREATE INDEX ON embeddings_imagen USING hnsw (vector_embedding vector_cosine_ops);

-- ===== Vistas para evitar triggers =====
-- El total se calcula al consultar; no se almacena duplicado en compra.
CREATE VIEW vista_total_compra AS
SELECT
  c.id_compra,
  COALESCE(SUM(dc.cantidad * dc.precio_unitario), 0) AS total
FROM compra c
LEFT JOIN detalle_compra dc ON dc.id_compra = c.id_compra
GROUP BY c.id_compra;

-- Disponibilidad: TRUE si el producto tiene receta y alcanza para preparar
-- al menos una unidad con las existencias actuales.
CREATE VIEW vista_disponibilidad AS
SELECT
  p.id_producto,
  p.nombre,
  (
    EXISTS (
      SELECT 1
      FROM producto_ingrediente pi
      WHERE pi.id_producto = p.id_producto
    )
    AND NOT EXISTS (
      SELECT 1
      FROM producto_ingrediente pi
      JOIN ingrediente i ON i.id_ingrediente = pi.id_ingrediente
      WHERE pi.id_producto = p.id_producto
        AND i.stock_ingrediente < pi.cantidad
    )
  ) AS disponibilidad
FROM producto p;

-- ===== Ejemplo manual de registro de una venta (sin triggers) =====
-- Reemplaza los IDs y cantidades por los datos reales.
-- Ejecuta todo el bloque como una sola transacción. Si alguna operación falla,
-- cancela con ROLLBACK en lugar de COMMIT.
--
-- BEGIN;
-- INSERT INTO detalle_compra (id_compra, id_producto, cantidad, precio_unitario)
-- VALUES (1, 2, 3, 5000.00);
--
-- Descontar los ingredientes usados en esa línea de venta:
-- UPDATE ingrediente i
-- SET stock_ingrediente = i.stock_ingrediente - (3 * pi.cantidad)
-- FROM producto_ingrediente pi
-- WHERE pi.id_producto = 2
--   AND pi.id_ingrediente = i.id_ingrediente;
--
-- COMMIT;
--
-- Consultar totales:       SELECT * FROM vista_total_compra;
-- Consultar disponibilidad: SELECT * FROM vista_disponibilidad;
