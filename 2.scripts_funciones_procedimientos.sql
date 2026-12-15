DELIMITER //

CREATE OR REPLACE FUNCTION fn_almacen_vigente(p_restoId INT)
RETURNS INT
READS SQL DATA
BEGIN
	DECLARE v_almacenId INT DEFAULT NULL;

	SELECT almacenId INTO v_almacenId
	FROM MovimientoAlmacen
	WHERE restoId = p_restoId
	  AND fechaSalida IS NULL
	ORDER BY fechaEntrada DESC
	LIMIT 1;

	RETURN v_almacenId;
END//

CREATE OR REPLACE FUNCTION fn_num_restos_museo(p_museoId INT)
RETURNS INT
READS SQL DATA
BEGIN
	DECLARE v_total INT DEFAULT 0;

	SELECT COUNT(*) INTO v_total
	FROM RestoOseo r
	JOIN Almacen a ON a.almacenId = r.almacenId
	WHERE a.museoId = p_museoId;

	RETURN v_total;
END//

CREATE OR REPLACE FUNCTION fn_dias_campania(p_campaniaId INT)
RETURNS INT
READS SQL DATA
BEGIN
	DECLARE v_dias INT DEFAULT NULL;

	SELECT DATEDIFF(COALESCE(fechaFin, CURDATE()), fechaInicio) INTO v_dias
	FROM Campaña
	WHERE campañaId = p_campaniaId;

	RETURN v_dias;
END//

CREATE OR REPLACE FUNCTION fn_es_numero_positivo(p_valor VARCHAR(10))
RETURNS BOOLEAN
DETERMINISTIC
BEGIN
	IF p_valor IS NULL THEN
		RETURN TRUE;
	END IF;

	IF p_valor NOT REGEXP '^[0-9]+([.][0-9]+)?$' THEN
		RETURN FALSE;
	END IF;

	RETURN CAST(p_valor AS DECIMAL(10,3)) > 0;
END//

CREATE OR REPLACE FUNCTION fn_dni_formato(p_dni VARCHAR(9))
RETURNS BOOLEAN
DETERMINISTIC
BEGIN
	IF p_dni IS NULL THEN
		RETURN FALSE;
	END IF;

	RETURN UPPER(p_dni) REGEXP '^[0-9]{8}[A-W]$';
END//


-- Comprueba que las fechas de una excavación estén dentro del periodo de su campaña.
CREATE OR REPLACE PROCEDURE sp_validar_fechas_excavacion(
	IN p_campaniaId INT,
	IN p_inicio DATE,
	IN p_fin DATE)
BEGIN
	DECLARE v_campInicio DATE;
	DECLARE v_campFin DATE;

	SELECT fechaInicio, fechaFin INTO v_campInicio, v_campFin
	FROM Campaña
	WHERE campañaId = p_campaniaId;

	IF p_fin IS NOT NULL AND p_fin < p_inicio THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La fecha de fin de la intervención no puede ser anterior a la de inicio.';
	END IF;

	IF p_inicio < v_campInicio THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La intervención no puede empezar antes del inicio de su campaña.';
	END IF;

	IF v_campFin IS NOT NULL AND (p_inicio > v_campFin OR p_fin > v_campFin) THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La intervención debe estar dentro del periodo de su campaña.';
	END IF;
END//

-- Comprueba que la fecha de un hallazgo no sea futura ni quede fuera de su campaña y excavación.
CREATE OR REPLACE PROCEDURE sp_validar_fechas_hallazgo(
	IN p_excavacionId INT,
	IN p_fecha DATE)
BEGIN
	DECLARE v_excFin DATE;
	DECLARE v_campInicio DATE;

	SELECT e.fechaIntervencionFinal, c.fechaInicio INTO v_excFin, v_campInicio
	FROM Excavacion e
	JOIN Campaña c ON c.campañaId = e.campañaId
	WHERE e.excavacionId = p_excavacionId;

	IF p_fecha > CURDATE() THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'No se admiten fechas de descubrimiento futuras.';
	END IF;

	IF p_fecha < v_campInicio THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'El hallazgo no puede ser anterior al inicio de la campaña.';
	END IF;

	IF v_excFin IS NOT NULL AND p_fecha > v_excFin THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'El hallazgo no puede ser posterior a la finalización de la intervención.';
	END IF;
END//

-- Mueve un resto a otro almacén, guarda el movimiento en el historial y actualiza su ubicación actual.
CREATE OR REPLACE PROCEDURE sp_registrar_movimiento(
	IN p_restoId INT,
	IN p_almacenDestinoId INT,
	IN p_fecha DATE,
	IN p_descripcion VARCHAR(150))
BEGIN
	DECLARE v_localizacion VARCHAR(255);
	DECLARE v_movActual INT DEFAULT NULL;
	DECLARE v_entradaActual DATE;
	DECLARE v_almacenActual INT;

	DECLARE EXIT HANDLER FOR SQLEXCEPTION
	BEGIN
		ROLLBACK;
		RESIGNAL;
	END;

	IF NOT EXISTS (SELECT 1 FROM RestoOseo WHERE restoId = p_restoId) THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El resto indicado no existe.';
	END IF;

	SELECT localizacion INTO v_localizacion
	FROM Almacen
	WHERE almacenId = p_almacenDestinoId;

	IF v_localizacion IS NULL THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El almacén de destino no existe.';
	END IF;

	START TRANSACTION;

	SELECT movimientoId, fechaEntrada, almacenId
	INTO v_movActual, v_entradaActual, v_almacenActual
	FROM MovimientoAlmacen
	WHERE restoId = p_restoId AND fechaSalida IS NULL
	LIMIT 1;

	IF v_movActual IS NOT NULL THEN
		IF v_almacenActual = p_almacenDestinoId THEN
			SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El resto ya se encuentra en ese almacén.';
		END IF;

		IF p_fecha < v_entradaActual THEN
			SIGNAL SQLSTATE '45000'
				SET MESSAGE_TEXT = 'La fecha de salida no puede ser anterior a la de entrada.';
		END IF;

		UPDATE MovimientoAlmacen
		SET fechaSalida = p_fecha
		WHERE movimientoId = v_movActual;
	END IF;

	INSERT INTO MovimientoAlmacen (movimientoId, fechaEntrada, fechaSalida, descripcionMovimiento, restoId, almacenId)
	SELECT COALESCE(MAX(movimientoId), 0) + 1, p_fecha, NULL, p_descripcion, p_restoId, p_almacenDestinoId
	FROM MovimientoAlmacen;

	UPDATE RestoOseo
	SET almacenId = p_almacenDestinoId,
	    ubicacionActual = v_localizacion
	WHERE restoId = p_restoId;

	COMMIT;
END//

-- Suma o resta unidades al stock de un material sin dejar que quede en negativo.
CREATE OR REPLACE PROCEDURE sp_actualizar_stock_material(
	IN p_materialId INT,
	IN p_variacion INT)
BEGIN
	DECLARE v_actual INT DEFAULT NULL;

	SELECT cantidadDisponibles INTO v_actual
	FROM MaterialExcavacion
	WHERE materialId = p_materialId;

	IF NOT EXISTS (SELECT 1 FROM MaterialExcavacion WHERE materialId = p_materialId) THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'El material indicado no existe.';
	END IF;

	IF COALESCE(v_actual, 0) + p_variacion < 0 THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La cantidad disponible no puede ser negativa.';
	END IF;

	UPDATE MaterialExcavacion
	SET cantidadDisponibles = COALESCE(cantidadDisponibles, 0) + p_variacion
	WHERE materialId = p_materialId;
END//

-- Cierra una campaña con su fecha de fin y la marca como finalizada.
CREATE OR REPLACE PROCEDURE sp_finalizar_campania(
	IN p_campaniaId INT,
	IN p_fechaFin DATE)
BEGIN
	DECLARE v_inicio DATE DEFAULT NULL;

	SELECT fechaInicio INTO v_inicio
	FROM Campaña
	WHERE campañaId = p_campaniaId;

	IF v_inicio IS NULL THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La campaña indicada no existe.';
	END IF;

	IF p_fechaFin < v_inicio THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La fecha de fin de la campaña no puede ser anterior a su inicio.';
	END IF;

	UPDATE Campaña
	SET fechaFin = p_fechaFin,
	    estadoCampaña = 'Finalizada'
	WHERE campañaId = p_campaniaId;
END//

-- Cambia el estado de una exposición comprobando que sea válido y coherente con sus fechas.
CREATE OR REPLACE PROCEDURE sp_cambiar_estado_exposicion(
	IN p_exposicionId INT,
	IN p_estado VARCHAR(20))
BEGIN
	DECLARE v_inicio DATE DEFAULT NULL;
	DECLARE v_fin DATE DEFAULT NULL;

	IF p_estado NOT IN ('Planificada', 'Activa', 'Finalizada', 'Suspendida') THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Estado no permitido (Planificada, Activa, Finalizada o Suspendida).';
	END IF;

	SELECT fechaInicio, fechaFin INTO v_inicio, v_fin
	FROM Exposicion
	WHERE exposicionId = p_exposicionId;

	IF NOT EXISTS (SELECT 1 FROM Exposicion WHERE exposicionId = p_exposicionId) THEN
		SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'La exposición indicada no existe.';
	END IF;

	IF p_estado = 'Activa' AND CURDATE() < v_inicio THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Una exposición no puede estar activa antes de su fecha de inicio.';
	END IF;

	IF p_estado = 'Finalizada' AND v_fin IS NOT NULL AND CURDATE() < v_fin THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Una exposición no puede finalizar antes de su fecha de cierre.';
	END IF;

	UPDATE Exposicion
	SET estadoExposicion = p_estado
	WHERE exposicionId = p_exposicionId;
END//

DELIMITER ;
