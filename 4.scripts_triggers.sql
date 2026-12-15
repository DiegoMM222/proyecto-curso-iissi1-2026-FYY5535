DELIMITER //

-- Valida las fechas de la excavación con el procedimiento al insertar.
CREATE OR REPLACE TRIGGER trg_excavacion_bi
BEFORE INSERT ON Excavacion
FOR EACH ROW
BEGIN
	CALL sp_validar_fechas_excavacion(NEW.campañaId, NEW.fechaIntervencionInicio, NEW.fechaIntervencionFinal);
END//

-- Valida las fechas de la excavación con el procedimiento al modificar.
CREATE OR REPLACE TRIGGER trg_excavacion_bu
BEFORE UPDATE ON Excavacion
FOR EACH ROW
BEGIN
	CALL sp_validar_fechas_excavacion(NEW.campañaId, NEW.fechaIntervencionInicio, NEW.fechaIntervencionFinal);
END//

-- Valida la fecha del hallazgo con el procedimiento al insertar.
CREATE OR REPLACE TRIGGER trg_hallazgo_bi
BEFORE INSERT ON Hallazgo
FOR EACH ROW
BEGIN
	CALL sp_validar_fechas_hallazgo(NEW.excavacionId, NEW.fechaDescubrimiento);
END//

-- Valida la fecha del hallazgo con el procedimiento al modificar.
CREATE OR REPLACE TRIGGER trg_hallazgo_bu
BEFORE UPDATE ON Hallazgo
FOR EACH ROW
BEGIN
	CALL sp_validar_fechas_hallazgo(NEW.excavacionId, NEW.fechaDescubrimiento);
END//

-- Impide que una campaña termine antes de empezar al insertar.
CREATE OR REPLACE TRIGGER trg_campania_bi
BEFORE INSERT ON Campaña
FOR EACH ROW
BEGIN
	IF NEW.fechaFin IS NOT NULL AND NEW.fechaFin < NEW.fechaInicio THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La fecha de fin de la campaña no puede ser anterior a su inicio.';
	END IF;
END//

-- Impide que una campaña termine antes de empezar al modificar.
CREATE OR REPLACE TRIGGER trg_campania_bu
BEFORE UPDATE ON Campaña
FOR EACH ROW
BEGIN
	IF NEW.fechaFin IS NOT NULL AND NEW.fechaFin < NEW.fechaInicio THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La fecha de fin de la campaña no puede ser anterior a su inicio.';
	END IF;
END//

-- Evita dos ubicaciones vigentes (con fn_almacen_vigente) y fechas incoherentes al insertar un movimiento.
CREATE OR REPLACE TRIGGER trg_movimiento_bi
BEFORE INSERT ON MovimientoAlmacen
FOR EACH ROW
BEGIN
	IF NEW.fechaSalida IS NOT NULL AND NEW.fechaSalida < NEW.fechaEntrada THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La fecha de salida no puede ser anterior a la de entrada.';
	END IF;

	IF NEW.fechaSalida IS NULL AND fn_almacen_vigente(NEW.restoId) IS NOT NULL THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'El resto todavía figura como custodiado en otro almacén.';
	END IF;
END//

-- Impide una fecha de salida anterior a la de entrada al modificar un movimiento.
CREATE OR REPLACE TRIGGER trg_movimiento_bu
BEFORE UPDATE ON MovimientoAlmacen
FOR EACH ROW
BEGIN
	IF NEW.fechaSalida IS NOT NULL AND NEW.fechaSalida < NEW.fechaEntrada THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La fecha de salida no puede ser anterior a la de entrada.';
	END IF;
END//

-- Actualiza la ubicación actual del resto cuando entra en un almacén.
CREATE OR REPLACE TRIGGER trg_movimiento_ai
AFTER INSERT ON MovimientoAlmacen
FOR EACH ROW
BEGIN
	IF NEW.fechaSalida IS NULL THEN
		UPDATE RestoOseo
		SET almacenId = NEW.almacenId,
		    ubicacionActual = (SELECT localizacion FROM Almacen WHERE almacenId = NEW.almacenId)
		WHERE restoId = NEW.restoId;
	END IF;
END//

-- Impide cantidades negativas de material al insertar.
CREATE OR REPLACE TRIGGER trg_material_bi
BEFORE INSERT ON MaterialExcavacion
FOR EACH ROW
BEGIN
	IF NEW.cantidadDisponibles < 0 THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La cantidad disponible no puede ser negativa.';
	END IF;
END//

-- Impide cantidades negativas de material al modificar.
CREATE OR REPLACE TRIGGER trg_material_bu
BEFORE UPDATE ON MaterialExcavacion
FOR EACH ROW
BEGIN
	IF NEW.cantidadDisponibles < 0 THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La cantidad disponible no puede ser negativa.';
	END IF;
END//

-- Exige longitud y altura positivas (con fn_es_numero_positivo) al insertar una medición.
CREATE OR REPLACE TRIGGER trg_medicion_bi
BEFORE INSERT ON medicionBiometrica
FOR EACH ROW
BEGIN
	IF NOT fn_es_numero_positivo(NEW.longitud) OR NOT fn_es_numero_positivo(NEW.altura) THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Las dimensiones deben ser valores numéricos positivos.';
	END IF;
END//

-- Exige longitud y altura positivas (con fn_es_numero_positivo) al modificar una medición.
CREATE OR REPLACE TRIGGER trg_medicion_bu
BEFORE UPDATE ON medicionBiometrica
FOR EACH ROW
BEGIN
	IF NOT fn_es_numero_positivo(NEW.longitud) OR NOT fn_es_numero_positivo(NEW.altura) THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Las dimensiones deben ser valores numéricos positivos.';
	END IF;
END//

-- Comprueba el formato del DNI (con fn_dni_formato) al insertar un usuario.
CREATE OR REPLACE TRIGGER trg_usuario_bi
BEFORE INSERT ON Usuario
FOR EACH ROW
BEGIN
	IF NOT fn_dni_formato(NEW.dni) THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'El formato del DNI no es válido.';
	END IF;
END//

-- Comprueba el formato del DNI (con fn_dni_formato) al modificar un usuario.
CREATE OR REPLACE TRIGGER trg_usuario_bu
BEFORE UPDATE ON Usuario
FOR EACH ROW
BEGIN
	IF NOT fn_dni_formato(NEW.dni) THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'El formato del DNI no es válido.';
	END IF;
END//

-- Valida fechas y estado de la exposición al insertar.
CREATE OR REPLACE TRIGGER trg_exposicion_bi
BEFORE INSERT ON Exposicion
FOR EACH ROW
BEGIN
	IF NEW.fechaFin IS NOT NULL AND NEW.fechaFin < NEW.fechaInicio THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La fecha de fin no puede ser anterior a la de inicio.';
	END IF;

	IF NEW.estadoExposicion NOT IN ('Planificada', 'Activa', 'Finalizada', 'Suspendida') THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Estado no permitido (Planificada, Activa, Finalizada o Suspendida).';
	END IF;

	IF NEW.estadoExposicion = 'Activa' AND CURDATE() < NEW.fechaInicio THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Una exposición no puede estar activa antes de su fecha de inicio.';
	END IF;

	IF NEW.estadoExposicion = 'Finalizada' AND NEW.fechaFin IS NOT NULL AND CURDATE() < NEW.fechaFin THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Una exposición no puede finalizar antes de su fecha de cierre.';
	END IF;
END//

-- Valida fechas y estado de la exposición al modificar.
CREATE OR REPLACE TRIGGER trg_exposicion_bu
BEFORE UPDATE ON Exposicion
FOR EACH ROW
BEGIN
	IF NEW.fechaFin IS NOT NULL AND NEW.fechaFin < NEW.fechaInicio THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'La fecha de fin no puede ser anterior a la de inicio.';
	END IF;

	IF NEW.estadoExposicion NOT IN ('Planificada', 'Activa', 'Finalizada', 'Suspendida') THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Estado no permitido (Planificada, Activa, Finalizada o Suspendida).';
	END IF;

	IF NEW.estadoExposicion = 'Activa' AND CURDATE() < NEW.fechaInicio THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Una exposición no puede estar activa antes de su fecha de inicio.';
	END IF;

	IF NEW.estadoExposicion = 'Finalizada' AND NEW.fechaFin IS NOT NULL AND CURDATE() < NEW.fechaFin THEN
		SIGNAL SQLSTATE '45000'
			SET MESSAGE_TEXT = 'Una exposición no puede finalizar antes de su fecha de cierre.';
	END IF;
END//

DELIMITER ;
