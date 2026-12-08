CREATE EXTENSION IF NOT EXISTS vector;

-- ===== Tablas relacionales =====
CREATE TABLE empleado (
  id_empleado    SERIAL PRIMARY KEY,
  nombre         VARCHAR(100) NOT NULL,
  email          VARCHAR(150) NOT NULL UNIQUE,
  cargo          VARCHAR(50)  NOT NULL CHECK (cargo IN ('cajero','administrador')),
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
  cantidad            NUMERIC(12,3) NOT NULL DEFAULT 0
    CHECK (cantidad >= 0)       -- rechaza la venta si falta ingrediente
);

-- Relación N:M Producto-Ingrediente
CREATE TABLE producto_ingrediente (
  id_producto    INT NOT NULL REFERENCES producto(id_producto) ON DELETE CASCADE,
  id_ingrediente INT NOT NULL REFERENCES ingrediente(id_ingrediente),
  cantidad_requerida NUMERIC(10,3) NOT NULL CHECK (cantidad_requerida > 0),  -- por unidad de producto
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
  tiempo_entrega INT CHECK (tiempo_entrega >= 0),  -- unidad (dias)
  PRIMARY KEY (id_proveedor, id_ingrediente)
);

CREATE TABLE venta (
  id_venta       SERIAL PRIMARY KEY,
  id_cliente     INT REFERENCES cliente(id_cliente),   -- opcional: NULL = cliente de mostrador
  id_empleado    INT NOT NULL REFERENCES empleado(id_empleado),
  fecha          TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  metodo_pago    VARCHAR(30) NOT NULL CHECK (metodo_pago IN ('efectivo','transferencia','tarjeta')),
  UNIQUE (id_venta, id_cliente)          -- destino de la FK compuesta de resena
);

-- Relación N:M Venta-Producto
CREATE TABLE detalle_venta (
  id_detalle      SERIAL PRIMARY KEY,
  id_venta        INT NOT NULL REFERENCES venta(id_venta) ON DELETE CASCADE,
  id_producto     INT NOT NULL REFERENCES producto(id_producto),
  cantidad        INT NOT NULL CHECK (cantidad > 0),             -- unidades del producto
  precio_unitario NUMERIC(12,2) NOT NULL CHECK (precio_unitario > 0),
  UNIQUE (id_venta, id_producto)          -- un producto aparece una sola vez por venta
);

-- Abastecimiento: pedido a un proveedor
CREATE TABLE pedido_proveedor (
  id_pedido       SERIAL PRIMARY KEY,
  id_proveedor    INT NOT NULL REFERENCES proveedor(id_proveedor),
  id_empleado     INT NOT NULL REFERENCES empleado(id_empleado),   -- quien registra el pedido
  fecha_pedido    TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  fecha_recepcion TIMESTAMP,                                       -- NULL mientras no llegue
  estado          VARCHAR(20) NOT NULL DEFAULT 'pendiente'
    CHECK (estado IN ('pendiente','recibido','cancelado')),
  -- solo un pedido recibido tiene fecha de recepción, y debe ser posterior al pedido
  CHECK ((estado = 'recibido') = (fecha_recepcion IS NOT NULL)),
  CHECK (fecha_recepcion IS NULL OR fecha_recepcion >= fecha_pedido)
);

-- Relación N:M Pedido_Proveedor-Ingrediente
CREATE TABLE detalle_pedido (
  id_pedido       INT NOT NULL REFERENCES pedido_proveedor(id_pedido) ON DELETE CASCADE,
  id_ingrediente  INT NOT NULL REFERENCES ingrediente(id_ingrediente),
  cantidad        NUMERIC(12,3) NOT NULL CHECK (cantidad > 0),         -- en la unidad_medida del ingrediente
  costo_unitario  NUMERIC(12,2) NOT NULL CHECK (costo_unitario >= 0),  -- costo real de este pedido
  PRIMARY KEY (id_pedido, id_ingrediente)
);

-- La reseña se liga al producto comprado en una venta de un cliente registrado
CREATE TABLE resena (
  id_resena      SERIAL PRIMARY KEY,
  id_venta       INT NOT NULL,
  id_producto    INT NOT NULL,
  id_cliente     INT NOT NULL,
  calificacion   SMALLINT NOT NULL CHECK (calificacion BETWEEN 1 AND 5),
  comentario     TEXT,
  fecha          TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  -- el producto debe haberse comprado en esa venta
  FOREIGN KEY (id_venta, id_producto) REFERENCES detalle_venta(id_venta, id_producto),
  -- el cliente debe ser el de esa venta (una venta de mostrador no tiene cliente y no se puede reseñar)
  FOREIGN KEY (id_venta, id_cliente)  REFERENCES venta(id_venta, id_cliente),
  -- una sola reseña por producto comprado
  UNIQUE (id_venta, id_producto)
);

-- Preguntas del experimento con su respuesta esperada (ground truth)
CREATE TABLE pregunta (
  id_pregunta      SERIAL PRIMARY KEY,
  texto            TEXT NOT NULL UNIQUE,
  ground_truth     TEXT NOT NULL,            -- respuesta correcta esperada
  id_requerimiento VARCHAR(10)               -- RF que prueba, p. ej. 'RF-08'
);

CREATE TABLE consulta (
  id_consulta         SERIAL PRIMARY KEY,
  id_empleado         INT NOT NULL REFERENCES empleado(id_empleado),
  id_pregunta         INT REFERENCES pregunta(id_pregunta),   -- NULL si no es del experimento
  texto_pregunta      TEXT,
  imagen_consulta     TEXT,                   -- ruta de la imagen de consulta
  estrategia_chunking VARCHAR(20)             -- NULL en consultas solo con imagen
    CHECK (estrategia_chunking IN ('fixed-size','sentence-aware','semantic')),
  respuesta           TEXT,                   -- respuesta generada por el LLM (la evalúa RAGAS)
  fecha               TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CHECK (texto_pregunta IS NOT NULL OR imagen_consulta IS NOT NULL),
  UNIQUE (id_pregunta, estrategia_chunking)   -- cada pregunta se corre una vez por estrategia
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

-- Entidad asociativa: Consulta - (Fragmento | Imagen)
-- Va después de embeddings_texto porque la referencia.
CREATE TABLE resultado_consulta (
  id_resultado    SERIAL PRIMARY KEY,
  id_consulta     INT NOT NULL REFERENCES consulta(id_consulta) ON DELETE CASCADE,
  id_fragmento    INT REFERENCES embeddings_texto(id_embedding),   -- fragmento de texto recuperado
  id_img          INT REFERENCES imagen(id_img),                   -- imagen recuperada
  posicion        INT NOT NULL CHECK (posicion >= 1),              -- 1 = el más parecido
  score_similitud FLOAT NOT NULL CHECK (score_similitud BETWEEN -1 AND 1),  -- similitud coseno
  CHECK (num_nonnulls(id_fragmento, id_img) = 1),                  -- XOR: fragmento o imagen
  UNIQUE (id_consulta, posicion)
);

-- ===== Índices vectoriales (distancia coseno) =====
CREATE INDEX ON embeddings_texto  USING hnsw (vector_embedding vector_cosine_ops);
CREATE INDEX ON embeddings_imagen USING hnsw (vector_embedding vector_cosine_ops);

-- ===== Índices en llaves foráneas =====
-- PostgreSQL no indexa las FK automáticamente. No se repiten las FK que ya quedan
-- cubiertas por el índice de una PK o de un UNIQUE que empieza por esa columna
-- (p. ej. detalle_venta.id_venta, resena.id_venta, evaluacion.id_consulta).
CREATE INDEX idx_producto_categoria        ON producto(id_categoria);
CREATE INDEX idx_imagen_producto           ON imagen(id_producto);
CREATE INDEX idx_prod_ing_ingrediente      ON producto_ingrediente(id_ingrediente);
CREATE INDEX idx_prov_ing_ingrediente      ON proveedor_ingrediente(id_ingrediente);
CREATE INDEX idx_venta_cliente             ON venta(id_cliente);
CREATE INDEX idx_venta_empleado            ON venta(id_empleado);
CREATE INDEX idx_detalle_venta_producto    ON detalle_venta(id_producto);
CREATE INDEX idx_pedido_proveedor          ON pedido_proveedor(id_proveedor);
CREATE INDEX idx_pedido_empleado           ON pedido_proveedor(id_empleado);
CREATE INDEX idx_detalle_pedido_ingred     ON detalle_pedido(id_ingrediente);
CREATE INDEX idx_resena_cliente            ON resena(id_cliente);
CREATE INDEX idx_consulta_empleado         ON consulta(id_empleado);
CREATE INDEX idx_emb_texto_producto        ON embeddings_texto(id_producto);
CREATE INDEX idx_emb_texto_resena          ON embeddings_texto(id_resena);
CREATE INDEX idx_emb_texto_cliente         ON embeddings_texto(id_cliente);
CREATE INDEX idx_emb_texto_categoria       ON embeddings_texto(id_categoria);
CREATE INDEX idx_resultado_fragmento       ON resultado_consulta(id_fragmento);
CREATE INDEX idx_resultado_img             ON resultado_consulta(id_img);

-- ===== Vistas  =====
-- El total se calcula al consultar; no se almacena duplicado en venta.
CREATE VIEW vista_total_venta AS
SELECT
  v.id_venta,
  COALESCE(SUM(dv.cantidad * dv.precio_unitario), 0) AS total
FROM venta v
LEFT JOIN detalle_venta dv ON dv.id_venta = v.id_venta
GROUP BY v.id_venta;

-- Disponibilidad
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
        AND i.cantidad < pi.cantidad_requerida
    )
  ) AS disponibilidad
FROM producto p;

-- ===== Ejemplo manual de registro de una venta (sin triggers) =====
-- Reemplaza los IDs y cantidades por los datos reales.
-- Ejecuta todo el bloque como una sola transacción. Si alguna operación falla,
-- cancela con ROLLBACK en lugar de COMMIT.
--
-- BEGIN;
-- INSERT INTO detalle_venta (id_venta, id_producto, cantidad, precio_unitario)
-- VALUES (1, 2, 3, 5000.00);
--
-- Descontar los ingredientes usados en esa línea de venta:
-- UPDATE ingrediente i
-- SET cantidad = i.cantidad - (3 * pi.cantidad_requerida)
-- FROM producto_ingrediente pi
-- WHERE pi.id_producto = 2
--   AND pi.id_ingrediente = i.id_ingrediente;
--
-- COMMIT;
--
-- Consultar totales:       SELECT * FROM vista_total_venta;
-- Consultar disponibilidad: SELECT * FROM vista_disponibilidad;

-- ===== Ejemplo manual de recepción de un pedido a proveedor (sin triggers) =====
-- Reemplaza el ID del pedido por el real. Ejecuta todo el bloque como una sola
-- transacción. Si el primer UPDATE no afecta ninguna fila (el pedido no existe
-- o no estaba pendiente), cancela con ROLLBACK para no sumar el stock dos veces.
--
-- BEGIN;
-- UPDATE pedido_proveedor
-- SET estado = 'recibido', fecha_recepcion = CURRENT_TIMESTAMP
-- WHERE id_pedido = 1 AND estado = 'pendiente';
--
-- Sumar al stock lo recibido en cada línea del pedido:
-- UPDATE ingrediente i
-- SET cantidad = i.cantidad + dp.cantidad
-- FROM detalle_pedido dp
-- WHERE dp.id_pedido = 1
--   AND dp.id_ingrediente = i.id_ingrediente;
--
-- COMMIT;
