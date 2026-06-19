/* =========================================================================================
   SCRIPT DE ACTUALIZACIÓN: PrcCrearOrdenesRASCALS
   Objetivo: 
   1. Extraer Código DANE (IdDepto + IdCiudad) en lugar de Nombre.
   2. Actualizar el Punto de Envío (000) en SIESA si el cliente ya existe.
   ========================================================================================= */

-- NOTA PARA EL DBA:
-- Por favor, ubique estos bloques dentro del código de su procedimiento almacenado 
-- Ecommerce.dbo.PrcCrearOrdenesRASCALS y reemplace las secciones correspondientes.

-- ============================================================================
-- BLOQUE 1: EXTRACCIÓN DEL CÓDIGO DE CIUDAD (DANE)
-- ============================================================================
-- BUSQUE ESTA LÍNEA ORIGINAL:
/*
Select @CiudadSiesa = Descripcion
  From [STILOTEX05\UNO].[Connexis].[dbo].[vwCiudades]
 Where Descripcion = @Ciudad COLLATE Latin1_general_CI_AI
*/

-- REEMPLÁCELA POR ESTAS LÍNEAS:
Declare @IdDepto Varchar(10)
Declare @IdCiudadDANE Varchar(10)

Select @CiudadSiesa = Rtrim(IdDepto) + Rtrim(IdCiudad),
       @IdDepto = Rtrim(IdDepto),
       @IdCiudadDANE = Rtrim(IdCiudad)
  From [STILOTEX05\UNO].[Connexis].[dbo].[vwCiudades]
 Where Descripcion = @Ciudad COLLATE Latin1_general_CI_AI


-- ============================================================================
-- BLOQUE 2: DETECCIÓN Y ACTUALIZACIÓN DEL CLIENTE EN SIESA
-- ============================================================================
-- BUSQUE ESTE BLOQUE ORIGINAL (Líneas previas al INSERT):
/*
--Selecciona todos los datos para hacer el envio de creacion de la orden de compra
Select @Consecutivo = Rtrim(Cast(@@SPID As VarChar)) + '_' + Rtrim(Replace(Replace(Replace(Replace(Convert(Varchar,GetDate(),121),':',''),'.',''),'-', ''),' ','')) 

Insert Into [STILOTEX05\UNO].[Temporales].[dbo].[MovimientoTmpGenerico00]
*/

-- INSERTE LA LÓGICA DE ACTUALIZACIÓN JUSTO ANTES DEL SELECT @Consecutivo:
If Exists (Select 1 From [STILOTEX05\UNO].StilotexUEE.dbo.t200_mm_terceros t Inner Join #Terceros temp On t.f200_nit = temp.Nit)
Begin
    -- El cliente ya existe. Actualizamos su dirección por defecto (Punto 000).
    Update cont
       Set cont.f015_direccion1 = temp.Direccion,
           cont.f015_id_ciudad = @IdCiudadDANE,
           cont.f015_id_depto = @IdDepto
      From [STILOTEX05\UNO].StilotexUEE.dbo.t015_mm_contactos cont
     Inner Join [STILOTEX05\UNO].StilotexUEE.dbo.t200_mm_terceros terc On cont.f015_rowid = terc.f200_rowid_contacto
     Inner Join #Terceros temp On terc.f200_nit = temp.Nit
End
