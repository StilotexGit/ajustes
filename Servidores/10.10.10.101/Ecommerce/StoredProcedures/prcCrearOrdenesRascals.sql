USE [Ecommerce]
GO
/****** Object:  StoredProcedure [dbo].[PrcCrearOrdenesRASCALS]    Script Date: 19/06/2026 02:48:00 p. m. ******/
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO

ALTER Procedure [dbo].[PrcCrearOrdenesRASCALS]
                 @IdOrdenManual Int = Null
				                 
   As
   SET TRANSACTION ISOLATION LEVEL READ UNCOMMITTED 
   Begin
	   Declare @BaseDatos As int
		      ,@Object Int
			  ,@Ordenes Nvarchar(max)
			  ,@Items Nvarchar(max)
			  ,@Ciudad Nvarchar(100)  
			  ,@CiudadSiesa Nvarchar(100)
			  ,@AuthToken Nvarchar(2000) 
			  ,@ContentType Nvarchar(100)
			  ,@FechaOrden Nvarchar(10)
			  ,@Direccion Nvarchar(1000)
			  ,@msg Nvarchar(2000)
			  ,@ItemsCount Int
			  ,@NumeroOrden Nvarchar(100)
			  ,@ObjetoPadre Int
			  ,@ObjetoDireccion Int
			  ,@ObjetoItem Int
			  ,@status int
			  ,@Usuario varchar(50)
	          ,@IdOrden Int
			  ,@Consecutivo varchar(100)
              ,@Respuesta varchar(2000)
			  ,@xOrigen Varchar(50)
	          ,@xCompaniaDestino Int
			  ,@Valor Varchar(2000)
              ,@Detalle Varchar(2000)
			  ,@TipoDocto Varchar(10)
			  ,@NroDocto int
			  ,@Departamento Varchar(50)
			  ,@valorFlete money = 0
			  
--ALTER DATABASE Ecommerce  
--SET COMPATIBILITY_LEVEL = 150;

		Set @xOrigen = 'BaseDeDatos'
	    Set @xCompaniaDestino = 1
	    Set @BaseDatos = 1 -- Base de datos producción es 1: StilotexUEE : o cualquier otro numero para pruebas 


	   --BEGIN TRY

	    If ( Select IsNull(Count(*),0)
		       From Plataformas
			  Where Plataforma = 'RASCALS'
			    And Activa = 'S' ) = 0
        Begin
            Return 0
        End  

		If Cursor_Status('global','OrdenesEcommerce_Cursor') > 0 
		Begin
			Close OrdenesEcommerce_Cursor 
			Deallocate OrdenesEcommerce_Cursor 
		End

		Declare OrdenesEcommerce_Cursor Cursor
			For
			   Select IdOrdenes
			         ,NumeroOrden
					 ,Convert(Varchar,cast(fechaorden as date),112)
			         ,Orden 
					 ,Items
				 From Ordenes 
				Where Plataforma = 'RASCALS'
				  And Estado = 'PENDIENTE' --PENDIENTE
				  And Cargue = 'AUTOMATICO'
				  And '1' = Case When @IdOrdenManual Is null Then '1'  Else '0' End 

				  Union

			   Select IdOrdenes
			         ,NumeroOrden
					 ,Convert(Varchar,cast(fechaorden as date),112)
			         ,Orden 
					 ,Items
				 From Ordenes 
				Where Plataforma = 'RASCALS'
				  And Estado = 'PENDIENTE' --PENDIENTE
				  And Cargue = 'AUTOMATICO'
				  And IdOrdenes = @IdOrdenManual 



			   Open OrdenesEcommerce_Cursor 
			   Fetch Next From OrdenesEcommerce_Cursor 
					   Into @IdOrden
					       ,@NumeroOrden
						   ,@FechaOrden
					       ,@Ordenes
						   ,@Items
					       
					        
				While @@FETCH_STATUS = 0
				Begin
				    Set  @TipoDocto = ''
					Set  @NroDocto = 0
					
					If exists (select * from tempdb..sysobjects  where id = object_id(N'tempdb..#Terceros'))
		               Drop table #Terceros

				    Select a.IdOrdenes
						  ,a.FechaOrden
						  ,JSON_VALUE(Orden,'$.billing_first_name') As Nombres
						  ,JSON_VALUE(Orden,'$.billing_last_name') As Apellidos
						  ,Replace(JSON_VALUE(Orden, '$.billing_doc_number'),' ','') As Nit
						  ,Replace(JSON_VALUE(Orden, '$.billing_doc_type'),' ','') As TipoDoc
						  ,0 As ItemsCount
						  ,Replace(JSON_VALUE(Orden, '$.shipping_address'),' ','') As Direccion 
						  ,JSON_VALUE(Orden,'$.ship_city.name') As Ciudad
						  ,JSON_VALUE(Orden,'$.shipping_phone') As Telefono
						  ,JSON_VALUE(Orden,'$.billing_email') As Correo
						  --,JSON_VALUE(Orden,'$.shipping_geo_state_id') As Pais
						  ,'Colombia' As Pais
					  Into #Terceros
					  From Ordenes a 
				 	 Where a.IdOrdenes = @IdOrden

					 Set @Ciudad = ''
					 Set @Departamento = ''
					 Set @CiudadSiesa = ''
					
					-- Obtiene la Ciudad en caso que no esté bien la de la plataforma y exista en maestro de ciudades
					Select @ItemsCount = a.ItemsCount
					      ,@Direccion = a.Direccion
						  ,@Departamento = Ltrim(Rtrim(a.Ciudad)) + ',' + Ltrim(Rtrim(a.Pais))
						  --,@Departamento = Substring(a.Pais,1,charindex(',',a.Pais,1)-1)
					      ,@Ciudad = Case When b.CiudadPlataforma Is Null Then Case When Charindex('(',a.Ciudad,1) = 0
																					Then a.Ciudad 
																					Else Rtrim(Ltrim(Substring(a.Ciudad,1,charindex('(',a.Ciudad,1)-1)))  
																				End
										  Else b.CiudadSIESA 
									  End
					  From #Terceros a Left Join Ciudades b On b.CiudadPlataforma = a.Ciudad

                     -- Obtiene la ciudad de Siesa con o sin tildes
					 Select @CiudadSiesa = Descripcion
                       From [STILOTEX05\UNO].[Connexis].[dbo].[vwCiudades]
                      Where Descripcion = @Ciudad COLLATE Latin1_general_CI_AI


					  If Not IsNull(@CiudadSiesa,'') = ''
					  Begin
					      Set @Ciudad = @CiudadSiesa
					  End


					-- Obtiene los Items
					If exists (select * from tempdb..sysobjects  where id = object_id(N'tempdb..#Items'))
	                   Drop table #Items

	                Select IdOrdenes
						   ,Case When CHARINDEX('/', p.Sku) > 0 
					            Then Substring(p.Sku,1,CHARINDEX('/', p.Sku)-1) 
								Else p.Sku end As Sku
						  ,IsNUll(p.ItemPrice,0) As Precio
						  ,IsNull(Ltrim(Rtrim(p.Tipo)),'') + ',' + IsNull(Ltrim(Rtrim(p.Titulo)),'') + ',' +
						   IsNull(Ltrim(Rtrim(p.Peso)),'') + ', x '+ IsNull(Ltrim(Rtrim(p.Cantidad)),'') As DescripcionItem
						  ,Sum(p.Quantity) As Cantidad
						  ,IsNull(b.Referencia,p.Sku) As Referencia
						  ,IsNull(b.Extension1,'') As Ext1
						  ,IsNull(b.Extension2,'') As Ext2
						  ,IsNull(b.Idproducto,'') As Idproducto
						  ,IsNull(c.DescripcionCriterio,'') As Categoria
						  ,ROW_NUMBER() OVER (ORDER BY p.Sku) As NroReg
					  Into #Items
					  From Ordenes a
					  Cross Apply OpenJson(a.Items ,'$')   
								  With (sku varchar(100) '$.product.sku',
										itemPrice money '$.price',
										Tipo varchar(200) '$.product.type',
										Titulo varchar(200) '$.product.article.title',
										Peso varchar(200) '$.product.article.data.para_peso',
										Cantidad varchar(200) '$.product.article.data.cantidad_x_paquete',
										Quantity Int '$.quantity'
									  ) As p
					  Left Join [STILOTEX05\UNO].[Connexis].[dbo].[VwProductosExtensiones] b On b.ReferenciaCompleta = Case When CHARINDEX('/', p.Sku) > 0 
					                                                                                                        Then Substring(p.Sku,1,CHARINDEX('/', p.Sku)-1) 
																															Else p.Sku End And 
																							b.compania = 1
					  Left Join [STILOTEX05\UNO].[Connexis].[dbo].[vwCriteriosProducto] c On c.IdProducto = b.IdProducto And 
																						c.codigoplan ='020' And 
																						c.codigocriterio in (2003,2004,2005,2006) And
																						c.compania = 1
				    Where IdOrdenes = @IdOrden
				    Group by p.Sku
						 ,a.IdOrdenes
						 ,p.Tipo
						 ,p.Titulo
						 ,p.Peso
						 ,p.Cantidad
						 ,p.itemPrice
						 ,b.Referencia
						 ,b.Extension1
						 ,b.Extension2 
						 ,b.Idproducto
						 ,c.DescripcionCriterio
					
					
				   
				   --Select * From #Terceros
				   --Select * From #TmpDireccionEnvio
				   --Select * From #TmpDireccionFacturacion
				   --Select * From #Items
				   --Select * From #ItemsCategoria


				   --- Verifica la Cantidad de items
					Select @ItemsCount = Sum(IsNull(Cantidad,0))
					  From #Items

				   --- Verifica si tiene Fletes

				    Select @valorFlete = IsNull(Sum(p.Fletes),0)
					  From Ordenes a
					 --Cross Apply OpenJson(a.Items ,'$.SuccessResponse.Body.OrderItems.OrderItem')   
					 Cross Apply OpenJson(a.Items,'$')   
							  	     With(Fletes money '$.shipping') As p
					 Where a.IdOrdenes = @IdOrden
					 

					If @valorFlete > 0
					Begin
						Insert Into #Items	
						Select @IdOrden As Idorden
						      ,'FLETES' As Sku
							  ,@valorFlete As Precio
							  ,'FLETES FACTURADOS A CLIENTES' As Descripcion
							  ,1 As cantidad
							  ,'FLETES' As Referencia
							  ,'' As Ext1
							  ,'' As Ext2
							  ,364 As Idproducto
							  ,'' As Categoria
							  ,50 As NroReg
							  ,0 As ValorEnvio
							  ,'Normal' As TipoOrden
					End
				    
				  

				   Select @Consecutivo = Rtrim(Cast(@@SPID As VarChar)) + '_' + Rtrim(Replace(Replace(Replace(Replace(Convert(Varchar,GetDate(),121),':',''),'.',''),'-', ''),' ','')) 

	               --Selecciona todos los datos para hacer el envío de creación del tercero
	
					Insert Into [STILOTEX05\UNO].[Temporales].[dbo].[MovimientoTmpGenerico00]
  						  ( Documento
						  ,Marca
						  ,CampoA01
						  ,CampoA02
						  ,CampoA03
						  ,CampoA04
						  ,CampoA05
						  ,CampoA10
						  ,CampoA11
						  ,CampoA12
						  ,CampoA13
						  ,CampoA14
						  ,CampoA15
						  ,CampoA16
						  ,CampoA17
						  ,CampoA18
						  ,CampoA20
						  ,CampoA23
						  ,CampoA129
						  ,CampoA130
						  ,UsuarioLogin
						  ,UsuarioTransaccion
						  ,Equipo
						  ,FechaMovimiento
						  ,FechaPeriodo
						  ,Consecutivo
   						  )
				   Select Distinct 'ECOMMERCE PLATAFORMAS PLANO'
						 ,'ECOMPLAT'
						 ,Case When a.TipoDoc = 'NIT' Then Substring(a.Nit,1,9) Else a.Nit End  As Documento
						 ,Case When a.TipoDoc = 'NIT' Then '' Else Upper(Substring(a.Nombres,1,40)) End As Nombres
						 ,Case When a.TipoDoc = 'NIT' Then '' Else Upper(Substring(a.Apellidos,1,29)) End  As Apellidos1
						 --,a.Nit As Cedula
						 --,Upper(Substring(a.Nombres,1,40)) As Nombres
						 --,Upper(Substring(a.Apellidos,1,29)) As Apellidos1
						 ,'' Apellidos2
						 ,a.Direccion
						 ,a.Telefono
						 ,a.Correo
						 ,a.Telefono
						 ,@Ciudad As Ciudad   
					     ,Case When a.TipoDoc = 'NIT' Then 'N' 
						       When a.TipoDoc = 'CE' Then 'E' 
							   When a.TipoDoc = 'CC' Then 'C' 
							   When a.TipoDoc = 'PP' Then 'P' 
				 			   Else 'C' End As TipoIdentificacion
						 ,Case When a.TipoDoc = 'NIT' Then '2' Else '1' End As Tipotercero
						 ,Case When a.TipoDoc = 'NIT' Then a.Nombres Else '' End As RazonSocial
						 ,0 As Cant
						 ,0 As Precio
						 ,0 As Nroreg
						 ,'RASCALS' As Plataforma
						 ,@BaseDatos As BaseDatos
						 ,1 As Compania
						 ,'terminal'
						 ,'terminal'
						 ,'terminal'
						 ,GetDate()
						 ,GetDate()
						 ,@Consecutivo
					  From #Terceros a 
				 
				   Exec [STILOTEX05\UNO].[Connexis].[dbo].[PrcInterfazPlataformasEcommerce] @Consecutivo, 'S', 'Tercero'

				   
				   If ( Select Isnull(Count(*),0) 
						  From [STILOTEX05\UNO].Temporales.dbo.[ErroresWebService] 
						 Where Consecutivo =  @Consecutivo ) > 0 --Errores en importación
					
				   Begin 	
						Select  @Valor = Valor
							   ,@Detalle = Detalle
						  from [STILOTEX05\UNO].Temporales.dbo.[ErroresWebService] 
						 Where Consecutivo = @Consecutivo
                 

						Update [Ecommerce].[dbo].[Ordenes]
						   Set MensajeError = Rtrim(Ltrim(@Valor)) + ' Detalle Dato: ' + @Detalle
						 Where IdOrdenes = @IdOrden
					  	 
					End
					Else -- Importación Correcta del tercero entonces crea la orden
					Begin
				        --Selecciona todos los datos para hacer el envío de creación de la orden de compra
						Select @Consecutivo = Rtrim(Cast(@@SPID As VarChar)) + '_' + Rtrim(Replace(Replace(Replace(Replace(Convert(Varchar,GetDate(),121),':',''),'.',''),'-', ''),' ','')) 

				        Insert Into [STILOTEX05\UNO].[Temporales].[dbo].[MovimientoTmpGenerico00]
  							  ( Documento
							  ,Marca
							  ,CampoA01
							  ,CampoA02
							  ,CampoA03
							  ,CampoA04
							  ,CampoA14
							  ,CampoA15
							  ,CampoA16
							  ,CampoA17
							  ,CampoA18
							  ,CampoA19
							  ,CampoA20
							  ,CampoA21
							  ,CampoA22
							  ,CampoA23
							  ,CampoA24
							  ,CampoA129
							  ,CampoA130
							  ,UsuarioLogin
							  ,UsuarioTransaccion
							  ,Equipo
							  ,FechaMovimiento
							  ,FechaPeriodo
							  ,Consecutivo
   							  )
					   Select 'ECOMMERCE PLATAFORMAS PLANO'
							 ,'ECOMPLAT'
							 ,Nit As Cedula
							 ,Nombres As Nombres
							 ,Apellidos As Apellidos1
							 ,Convert(Varchar(8),Cast(a.FechaOrden As Date),112) As FechaDocto
							 ,IsNull(b.Referencia,'') As Referencia
							 ,IsNull(b.Ext1,'') As Ext1
							 ,IsNull(b.Ext2,'') As Ext2
							 ,IsNull(b.Cantidad,0) As Cantidad
							 ,IsNull(b.Precio,0) As Precio
							 ,@NumeroOrden As NroOrden
							 ,b.NroReg
							 ,@NumeroOrden As Notas
							 ,IsNUll(b.DescripcionItem,'') As DescripcionItem
							 ,'RASCALS' As Plataforma
							 ,'LNA01' As Bodega
							 ,@BaseDatos As BaseDatos
							 ,1 As Compania
							 ,'terminal'
							 ,'terminal'
							 ,'terminal'
							 ,GetDate()
							 ,GetDate()
							 ,@Consecutivo
						  From #Terceros a Left Join #Items b on b.IdOrdenes = a.IdOrdenes
						
					   Exec [STILOTEX05\UNO].[Connexis].[dbo].[PrcInterfazPlataformasEcommerce] @Consecutivo, 'S', 'Pedido'

					   If ( Select Isnull(Count(*),0) 
							  From [STILOTEX05\UNO].Temporales.dbo.[ErroresWebService] 
							 Where Consecutivo =  @Consecutivo ) > 0 --Errores en importación
					
					   Begin 	
							Select  @Valor = Valor
								   ,@Detalle = Detalle
							  from [STILOTEX05\UNO].Temporales.dbo.[ErroresWebService] 
							 Where Consecutivo = @Consecutivo

							Update [Ecommerce].[dbo].[Ordenes]
								Set MensajeError = Rtrim(Ltrim(@Valor)) + ' Detalle Dato: ' + @Detalle
							  Where IdOrdenes = @IdOrden
						End
				        Else
				        Begin  --Importación Correcta 
						    If @BaseDatos = 1
							Begin
								Select @TipoDocto = Rtrim([f430_id_tipo_docto]) 
								      ,@NroDocto = f430_consec_docto
								  From [STILOTEX05\UNO].StilotexUEE.dbo.[t430_cm_pv_docto]
								 Where [f430_id_cia] =  1 
								   And [f430_id_tipo_docto] In ('PE')
								   And [f430_num_docto_referencia] = @NumeroOrden	
                                  Order by f430_consec_docto Desc


								Insert Into [dbo].[Productos]
									   ([Referencia]
									   ,[Descripcion]
									   ,[IdRowItemExt]
									   ,[IdRowMov]
									   ,[IdOrden]
									   ,Bodega
									   ,[CantidadPedida])
								 Select c.ReferenciaCompleta
									  ,Rtrim(Ltrim(b.f431_detalle)) As DetalleProducto
									  ,b.f431_rowid_item_ext As IdRowItemExt
									  ,b.f431_rowid As RowIdMovItem
									  ,@IdOrden
									  ,'LNA01'
									  ,b.f431_cant_pedida_base As CantidadPedidaBase
								  From [STILOTEX05\UNO].StilotexUEE.dbo.[t430_cm_pv_docto] a    Inner Join
									   [STILOTEX05\UNO].StilotexUEE.dbo.[t431_cm_pv_movto] b   On ( a.f430_rowid = b.f431_rowid_pv_docto And
																												  a.f430_id_cia = b.f431_id_cia )
																											 Inner Join 
									   [STILOTEX05\UNO].Connexis.dbo.vwProductosExtensiones c  On ( b.[f431_id_cia] = c.Compania And
																			                                     b.[f431_rowid_item_ext] = c.IdRowExtension )
								Where a.f430_id_tipo_docto = @TipoDocto
								   And a.f430_consec_docto = @NroDocto
								   And c.ReferenciaCompleta <> 'FLETES'


							End
							Else
							Begin
								Select  @TipoDocto = Rtrim([f430_id_tipo_docto])
								       ,@NroDocto = f430_consec_docto
								  From [STILOTEX05\UNO].xxPrototipo.dbo.[t430_cm_pv_docto] 
								 Where [f430_id_cia] =  1 
								   And [f430_id_tipo_docto] In ('PE')
								   And [f430_num_docto_referencia] = @NumeroOrden	
                                 Order by f430_consec_docto Desc

								Insert Into [dbo].[Productos]
									   ([Referencia]
									   ,[Descripcion]
									   ,[IdRowItemExt]
									   ,[IdRowMov]
									   ,[IdOrden]
									   ,Bodega
									   ,[CantidadPedida])
								 Select c.ReferenciaCompleta
									  ,Rtrim(Ltrim(b.f431_detalle)) As DetalleProducto
									  ,b.f431_rowid_item_ext As IdRowItemExt
									  ,b.f431_rowid As RowIdMovItem
									  ,@IdOrden
									  ,'LNA01'
									  ,b.f431_cant_pedida_base As CantidadPedidaBase
								  From [STILOTEX05\UNO].xxPrototipo.dbo.[t430_cm_pv_docto] a    Inner Join
									   [STILOTEX05\UNO].xxprototipo.dbo.[t431_cm_pv_movto] b   On ( a.f430_rowid = b.f431_rowid_pv_docto And
																												  a.f430_id_cia = b.f431_id_cia )
																											 Inner Join 
									   [STILOTEX05\UNO].Connexis.dbo.vwProductosExtensiones c On ( b.[f431_id_cia] = c.Compania And
																			                                     b.[f431_rowid_item_ext] = c.IdRowExtension )
								Where a.f430_id_tipo_docto = @TipoDocto
								   And a.f430_consec_docto = @NroDocto
								   And c.ReferenciaCompleta <> 'FLETES'

							End
						    

							Update [Ecommerce].[dbo].[Ordenes]
								Set Estado = 'SUBIDO_SIESA'
								   ,TipoDoctoSIESA = @TipoDocto
								   ,NroDoctoSIESA = @NroDocto  
								   ,MensajeError = ''
								   ,CantidadItems = @ItemsCount
								   ,TipoDocumento = 'Pedido'
								   ,Direccion = Rtrim(Ltrim(@Direccion)) --+ '(' + Rtrim(Ltrim(@Ciudad)) + '-' + Rtrim(Ltrim(@Departamento))
								   ,Ciudad = @Departamento
							  Where IdOrdenes = @IdOrden

							If (Select IsNull(Count(Distinct Categoria),0) 
								 From #Items
								 Where Categoria <> '') > 1
						    Begin
							   Update [Ecommerce].[dbo].[Ordenes]
								   Set Categoria = 'COMPARTIDO'
								 Where Idordenes = @IdOrden
						    End
                     
						    If (Select IsNull(Count(Distinct Categoria),0) 
								  From #Items
								 Where Categoria <> '') = 1
						    Begin
							    Update [Ecommerce].[dbo].[Ordenes]
								   Set Categoria = (Select Distinct Categoria From #Items Where Categoria <> '')
								 Where IdOrdenes = @IdOrden
						    End

					    End
					End
				 
				   Fetch Next From OrdenesEcommerce_Cursor 
						   Into  @IdOrden
					       ,@NumeroOrden
						   ,@FechaOrden
					       ,@Ordenes
						   ,@Items
					       
	
			End	  
		
		Close OrdenesEcommerce_Cursor 
		Deallocate OrdenesEcommerce_Cursor 
		   

	End

