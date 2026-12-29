# WISH. v1.0

Aplicación de listas de deseos para Alejandro. HTML, CSS y JavaScript sin compilación. Diseño adaptable, PWA, catálogo para visitantes y modo administrador.

## 1. Probar sin Supabase
Abre `index.html` desde un servidor estático. Por ejemplo, con Python en la carpeta del proyecto:
```bash
python -m http.server 8000
```
Abre http://localhost:8000. Si las credenciales de config.js están vacías, WISH usa un modo de demostración con cuatro deseos de ejemplo. Puedes editar, crear, borrar, probar las vistas públicas, compartir de forma local y reservar. Los datos se guardan en localStorage del navegador, no en la nube. El HTML autónomo WISH-demo.html también permite probar sin servidor, salvo las restricciones del navegador sobre archivos locales. Los productos de ejemplo no se trasladan automáticamente a Supabase.

## 2. Preparar Supabase
1. Crea un proyecto NUEVO en Supabase (se recomienda no reutilizar la base de datos de ABYSS).
2. Abre SQL Editor > New query, pega `supabase.sql` y ejecútalo. Crea las tablas, las funciones públicas controladas, las políticas RLS y el bucket de imágenes.
3. En Authentication > Users, crea manualmente tu usuario con correo y contraseña. Confirma su email si hace falta.
4. Copia su User UID desde la tabla de usuarios. En SQL Editor ejecuta esta consulta sustituyendo únicamente el UUID:
```sql
insert into public.wish_admins (user_id)
values ('TU-UUID-DE-USUARIO'::uuid)
on conflict do nothing;
```
5. En Authentication > Settings, desactiva el registro público de usuarios (solo necesita tu cuenta de administrador).
6. Copia la Project URL y la clave publishable (o la antigua anon public). NUNCA uses service_role ni una clave secreta en la web.
7. Abre `config.js` y rellena:
```js
window.WISH_CONFIG = {
  supabaseUrl: "https://TU-PROYECTO.supabase.co",
  supabaseKey: "TU-CLAVE-PUBLICABLE",
  ownerName: "Alejandro"
};
```
8. El título global de la vista pública se define en la función wish_public_catalog del SQL ("Los deseos de Alejandro"). Si lo cambias, ajusta también esa función.

## 3. Publicar en GitHub Pages
1. Crea un repositorio WISH en GitHub.
2. Sube el contenido del ZIP (no una carpeta contenedora adicional) a la raíz del repositorio. Usa los archivos index.html, styles.css, app.js, config.js, qr.js, manifest.webmanifest, sw.js y assets/. Puedes incluir README.md, LICENSE-QR.txt y supabase.sql; el SQL no contiene credenciales.
3. En Settings > Pages, configura Deploy from a branch: main / (root).
4. Espera al enlace de GitHub Pages. Abre https://TU-USUARIO.github.io/WISH/?admin=1 para iniciar sesión. La URL sin parámetros es la vista pública si no tienes una sesión activa; ?share=main abre siempre el catálogo público.
5. Crea tus primeros deseos, listas y enlaces desde el apartado Compartir.
6. Comprueba en una ventana privada que los deseos privados y conseguidos no aparecen y que la lista con presupuesto filtra bien. Haz una reserva de prueba desde otro navegador y verifica que aparece como reservada en la vista visitante.

## 4. iPhone / iPad
Abre la URL HTTPS publicada en Safari y pulsa Compartir > Añadir a pantalla de inicio. El icono oficial de WISH y el modo standalone están configurados. El menú de cinco pantallas queda en la parte inferior, respetando el indicador de inicio y la zona segura. Los inputs, textarea y select son de 16 px para evitar el zoom automático habitual de Safari, sin desactivar el zoom manual. El catálogo tiene filtros plegables para pantallas pequeñas. El service worker almacena el shell; editar o consultar datos de Supabase requiere conexión. El modo demo usa almacenamiento local.

## 5. Fotografías, privacidad y reservas
- Pega la dirección directa de la foto, no el enlace a una página de resultados. La app interpreta el parámetro imgurl de enlaces compatibles de Google. Algunos sitios bloquean imágenes externas; en esos casos sube una fotografía JPG, PNG o WebP para la que tengas derechos de uso.
- Puedes guardar hasta seis imágenes y ocho tiendas por deseo. Las imágenes subidas se comprimen en el dispositivo cuando es posible y se guardan en Supabase Storage. Las imágenes por URL se conservan como enlaces, no como una copia del archivo.
- Los objetos del bucket son públicos si se conoce su URL, incluso si el deseo es privado. No subas imágenes sensibles. Los archivos eliminados del deseo o los que se suben antes de cancelar pueden quedar en el bucket y puedes borrarlos desde Storage.
- Los deseos privados/conseguidos, las listas internas y los secretos de reserva están protegidos mediante RLS y funciones SQL; los visitantes reciben únicamente datos públicos. Los enlaces personalizados son links de acceso, no contraseñas: cualquier persona que reciba uno puede ver su contenido, y los deseos públicos también aparecen en el catálogo principal.
- La reserva es anónima. Una clave única de base de datos evita reservas duplicadas. La persona que reserva puede cancelar en el mismo navegador mediante un secreto local. El modo administrador no revela reservas, aunque el propietario podría verlas al consultar la vista pública; no hay notificaciones.
- Las reservas anónimas pueden ser abusadas si el enlace se difunde mucho. Para un uso público masivo, convendría añadir verificación o límites de frecuencia en una próxima versión.
- El modo demo permite probar las funciones de forma local, no es una infraestructura multiusuario.

## 6. Archivos y comprobaciones
- index.html: estructura.
- styles.css: identidad visual y responsive.
- app.js: lógica, API de Supabase y modo demo.
- config.js: URL y clave pública.
- supabase.sql: esquema y políticas.
- manifest.webmanifest, sw.js, assets/: instalación PWA.
- qr.js, LICENSE-QR.txt: generación de QR sin servicio externo, utilizando la biblioteca MIT incluida.

La demo se ha probado en Chrome: creación y persistencia de deseos, foto por URL, etiquetas, tienda, filtrado de enlace y reserva/cancelación. La configuración Supabase real requiere un proyecto del usuario para poder verificar autenticación, almacenamiento, reglas RLS y concurrencia. Prueba también el teclado y el zoom en tu iPhone físico antes de adoptar la versión definitiva.
