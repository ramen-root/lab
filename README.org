# DevOps-Projects

construir un cluster kubernetes       20 puntos
 a) (al menos un worker y un control plane)
 b) creación de volumen persistente 
   b.1 crear servidor nfs para crear un csi driver de storage nfs y poder crear volumenes
2. crear una aplicación o pagina web que se conecte a una base de datos 20 puntos
 a) construir una base de  datos con volumen persistente 
 b) la aplicación o página web debe conectarse a la base de datos
3.   la aplicación página web debe ter comunicación con la red lan 10 puntos
      con los servicios y puertos pueden alcanzar la red, 
      si utilizan service mesh  (istio) o balanceador  (haproxy) son puntos extra en el proyecto 15 puntos
4. monitoreo con prometheus y grafana (opcional), kiali, etc. mostrar graficas de consumo de base de datos, del servidor web o aplicación y consumo de recursos kubernetes (20 puntos)
agregar servicio de logs (Elasticsearch)  7.5 puntos y trazabilidad (jaeger) 7.5 puntos
importante que los servicios anteriormente mencionados esten conectados a la infraestructura y microservicios para observar graficos. 
5. agregar en un esquema de CICD, en agregar el deployment a jenkins, con pipeline crear todo el flujo de despliegue del servicio. 20 puntos
ejemplo
1 paso. crear secret, storage class y volumen persistente
2do paso: crear volumenes persistentes y crear los deployments (db y webserver)
3er paso: servicios y/o service mesh
6. documentación  como si fueran a presentarlo a una empresa 10 puntos