# PaquExpress – Sistema de Gestión de Paquetería
Proyecto integrador desarrollado con FastAPI, Flutter y MySQL.

Este repositorio contiene:
- Aplicación móvil desarrollada en Flutter.
- API REST desarrollada en FastAPI.
- Script de base de datos en MySQL.
- Documentación básica de instalación y uso.

------------------------------------------------------------

## 1. Estructura del Repositorio

paquexpress/
│── api/
│     ├── main.py
│     ├── requirements.txt
│     └── uploads/
│
│── db/
│     └── paquexpress_db.sql
│
│── flutter_app/
│     ├── lib/
│     ├── android/
│     ├── ios/
│     ├── web/
│     ├── pubspec.yaml
│     └── archivos necesarios de Flutter
│
└── README.md

------------------------------------------------------------

## 2. Base de Datos (MySQL)

1. Crear la base de datos:
CREATE DATABASE paquexpress;

2. Importar el archivo:
db/paquexpress_db.sql

------------------------------------------------------------

## 3. API con FastAPI

### Instalación de dependencias
Ingresar al directorio de la API:
cd api

Instalar dependencias:
pip install -r requirements.txt

### Ejecutar la API
uvicorn main:app --reload

La API estará disponible en:
http://127.0.0.1:8000

------------------------------------------------------------

## 4. Aplicación Flutter

### Instalar dependencias
Ingresar a la carpeta del proyecto móvil y ejecutar:
flutter pub get

### Ejecutar la app
flutter run

------------------------------------------------------------

## 5. Tecnologías Utilizadas

Backend: FastAPI  
Base de datos: MySQL  
Aplicación móvil: Flutter  
Servidor de desarrollo: Uvicorn  
Manejo de contraseñas: bcrypt  
Formato de respuesta: JSON  

------------------------------------------------------------

## 6. Notas Finales

- El directorio api/uploads se utiliza para almacenar las imágenes enviadas desde Flutter.
- La API proporciona los endpoints necesarios para el manejo de paquetes.
- La aplicación Flutter consume directamente estos endpoints.

------------------------------------------------------------