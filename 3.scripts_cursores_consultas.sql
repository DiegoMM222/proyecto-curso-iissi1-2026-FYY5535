-- ============================================================
-- CONSULTAS SENCILLAS (versión simplificada)
-- ============================================================

-- Valores que usan algunas consultas (cámbialos para probar otros datos)
SET @yacimientoId = 1;
SET @campaniaId   = 3;
SET @exposicionId = 1;
SET @restoId      = 3;
SET @especie      = 'Turiasaurus';
SET @desde        = '2024-01-01';
SET @hasta        = '2025-12-31';


-- Lista de todos los yacimientos
SELECT yacimientoId, nombre, localizacion
FROM Yacimiento;

-- Cuántas campañas ha tenido cada yacimiento
SELECT y.nombre, COUNT(c.campañaId) AS numCampañas
FROM Yacimiento y
LEFT JOIN Campana c ON c.yacimientoId = y.yacimientoId
GROUP BY y.yacimientoId, y.nombre;

-- Campañas con el nombre del yacimiento donde se hicieron
SELECT c.campañaId, c.fechaInicio, c.fechaFin, c.estadoCampaña, y.nombre AS yacimiento
FROM Campana c
JOIN Yacimiento y ON y.yacimientoId = c.yacimientoId
ORDER BY c.fechaInicio;

-- Campañas de un yacimiento concreto (@yacimientoId)
SELECT campañaId, fechaInicio, fechaFin, estadoCampaña
FROM Campana
WHERE yacimientoId = @yacimientoId;

-- Usuarios que participaron en una campaña concreta (@campaniaId)
SELECT u.nombre, u.perfilProfesional
FROM ParticipacionCampana p
JOIN Usuario u ON u.usuarioId = p.usuarioId
WHERE p.campañaId = @campaniaId;

-- Excavaciones de una campaña concreta (@campaniaId)
SELECT excavacionId, localizacionConcreta, fechaIntervencionInicio, fechaIntervencionFin
FROM Excavacion
WHERE campañaId = @campaniaId;

-- Materiales con pocas unidades (menos de 10)
SELECT descripcion, cantidadDisponible
FROM MaterialExcavacion
WHERE cantidadDisponible < 10
ORDER BY cantidadDisponible;

--  Hallazgos con el lugar de la excavación donde se encontraron
SELECT h.hallazgoId, h.fechaDescubrimiento, e.localizacionConcreta
FROM Hallazgo h
JOIN Excavacion e ON e.excavacionId = h.excavacionId
ORDER BY h.fechaDescubrimiento;

-- Hallazgos descubiertos entre dos fechas (@desde y @hasta)
SELECT hallazgoId, fechaDescubrimiento, contextoOriginal
FROM Hallazgo
WHERE fechaDescubrimiento BETWEEN @desde AND @hasta
ORDER BY fechaDescubrimiento;

-- Listado de restos óseos ordenados por número de catálogo
SELECT numeroCatalogo, descripcion, estadoConservacion, ubicacionActual
FROM RestoOseo
ORDER BY numeroCatalogo;

-- Clasificación taxonómica de cada resto
SELECT r.numeroCatalogo, t.nivelTaxonomico, t.estadoIdentificacion
FROM ClasificacionTaxonomica t
JOIN RestoOseo r ON r.restoId = t.restoId
ORDER BY r.numeroCatalogo;

-- Restos que pertenecen a una especie concreta (@especie)
SELECT r.numeroCatalogo, r.descripcion, t.nivelTaxonomico
FROM ClasificacionTaxonomica t
JOIN RestoOseo r ON r.restoId = t.restoId
WHERE t.nivelTaxonomico LIKE CONCAT('%', @especie, '%');

-- Restos que son de dinosaurios
SELECT r.numeroCatalogo, t.nivelTaxonomico
FROM ClasificacionTaxonomica t
JOIN RestoOseo r ON r.restoId = t.restoId
WHERE t.nivelTaxonomico LIKE 'Dinosauria%';

-- Patologías (lesiones o enfermedades) detectadas en cada resto
SELECT r.numeroCatalogo, p.descripcion, p.localizacionAtomica
FROM Patologia p
JOIN RestoOseo r ON r.restoId = p.restoId;

-- Mediciones biométricas de cada resto
SELECT r.numeroCatalogo, m.longitud, m.altura
FROM MedicionBiometrica m
JOIN RestoOseo r ON r.restoId = m.restoId;

-- Museos con su nombre y teléfono
SELECT i.nombre, i.telefono, m.colecciones
FROM Museo m
JOIN Institucion i ON i.institucionId = m.institucionId;

-- Almacenes con el nombre del museo al que pertenecen
SELECT a.almacenId, a.localizacion, i.nombre AS museo
FROM Almacen a
JOIN Institucion i ON i.institucionId = a.museoId;

-- Cuántos restos hay guardados en cada almacén
SELECT almacenId, COUNT(*) AS numRestos
FROM RestoOseo
GROUP BY almacenId;

-- Historial de movimientos de almacén de un resto (@restoId)
SELECT movimientoId, fechaEntrada, fechaSalida, descripcionMovimiento, almacenId
FROM MovimientoAlmacen
WHERE restoId = @restoId
ORDER BY fechaEntrada;

-- Usuarios con el nombre de la institución donde trabajan
SELECT u.nombre, u.perfilProfesional, i.nombre AS institucion
FROM Usuario u
JOIN Institucion i ON i.institucionId = u.institucionId
ORDER BY i.nombre;

-- Empresas con su nombre y teléfono
SELECT i.nombre, i.telefono
FROM Empresa e
JOIN Institucion i ON i.institucionId = e.institucionId;

-- Exposiciones que están activas ahora mismo
SELECT nombre, fechaInicio, fechaFin
FROM Exposicion
WHERE estadoExposicion = 'Activa';

-- Restos que se muestran en una exposición concreta (@exposicionId)
SELECT r.numeroCatalogo, r.descripcion
FROM Exposicion_RestoOseo xr
JOIN RestoOseo r ON r.restoId = xr.restoId
WHERE xr.exposicionId = @exposicionId;
