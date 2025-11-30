from fastapi import FastAPI, Depends, HTTPException, File, UploadFile, Form
from fastapi.security import OAuth2PasswordRequestForm
from sqlalchemy import create_engine, Column, Integer, String, TIMESTAMP, ForeignKey, Float
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import sessionmaker, relationship
from passlib.context import CryptContext
import jwt, os, shutil
from datetime import datetime, timedelta
from fastapi.middleware.cors import CORSMiddleware

# Configuracion
DATABASE_URL = "mysql+pymysql://root@localhost/paquexpress_db"
SECRET = "zXm8#Jp9!qL6$vA7@kE0&yB"
UPLOAD_DIR = "./uploads"
os.makedirs(UPLOAD_DIR, exist_ok=True)

pwd_context = CryptContext(schemes=["pbkdf2_sha256"], deprecated="auto")
Base = declarative_base()
engine = create_engine(DATABASE_URL, echo=False)
SessionLocal = sessionmaker(bind=engine, autocommit=False, autoflush=False)

# Modelos
class Agente(Base):
    __tablename__ = "agentes"
    id = Column(Integer, primary_key=True, index=True)
    username = Column(String(100), unique=True, index=True)
    password_hash = Column(String(255))
    nombre = Column(String(150))

class Paquete(Base):
    __tablename__ = "paquetes"
    id = Column(Integer, primary_key=True, index=True)
    package_id = Column(String(100), unique=True, index=True)
    direccion = Column(String(255))
    destinatario = Column(String(150))
    estado = Column(String(50), default="pendiente")

class Entrega(Base):
    __tablename__ = "entregas"
    id = Column(Integer, primary_key=True, index=True)
    paquete_id = Column(Integer, ForeignKey("paquetes.id"))
    agente_id = Column(Integer, ForeignKey("agentes.id"))
    foto_path = Column(String(255))
    gps_lat = Column(Float)
    gps_lng = Column(Float)
    entregado_at = Column(TIMESTAMP, default=datetime.utcnow)

# Create DB tables (solo primera vez)
# Base.metadata.create_all(bind=engine)

# Util
def hash_password(pwd: str) -> str:
    return pwd_context.hash(pwd)

def verify_password(plain, hashed) -> bool:
    return pwd_context.verify(plain, hashed)

def create_token(data: dict, expires_minutes=60*24):
    to_encode = data.copy()
    expire = datetime.utcnow() + timedelta(minutes=expires_minutes)
    to_encode.update({"exp": expire})
    return jwt.encode(to_encode, SECRET, algorithm="HS256")

def decode_token(token: str):
    try:
        payload = jwt.decode(token, SECRET, algorithms=["HS256"])
        return payload
    except jwt.ExpiredSignatureError:
        raise HTTPException(401, "Token expirado")
    except Exception:
        raise HTTPException(401, "Token inválido")

# Inicio sesion DB
def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()

app = FastAPI()

# Endpoints
origins = [
    "http://localhost",
    "http://127.0.0.1",
    "http://localhost:54889",
    "http://127.0.0.1:9102",

    "http://localhost:55000", 
    "http://127.0.0.1:55000",
]

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.post("/auth/register")
def register(username: str = Form(...), password: str = Form(...), nombre: str = Form(None), db=Depends(get_db)):
    # Registro simple
    if db.query(Agente).filter_by(username=username).first():
        raise HTTPException(400, "Usuario ya existe")
    agente = Agente(username=username, password_hash=hash_password(password), nombre=nombre)
    db.add(agente); db.commit(); db.refresh(agente)
    return {"msg": "creado"}

@app.post("/auth/login")
def login(form: OAuth2PasswordRequestForm = Depends(), db=Depends(get_db)):
    user = db.query(Agente).filter_by(username=form.username).first()
    if not user or not verify_password(form.password, user.password_hash):
        raise HTTPException(status_code=400, detail="Credenciales inválidas")
    token = create_token({"sub": user.username, "id": user.id})
    return {"access_token": token, "token_type": "bearer"}

# Dependencia simple para obtener agente desde token
from fastapi import Header
def get_current_agente(authorization: str = Header(None), db=Depends(get_db)):
    if not authorization:
        raise HTTPException(401, "Se requiere autorización")
    try:
        scheme, token = authorization.split()
    except:
        raise HTTPException(401, "Header mal formado")
    payload = decode_token(token)
    agente = db.query(Agente).filter_by(id=payload.get("id")).first()
    if not agente:
        raise HTTPException(401, "Agente no encontrado")
    return agente

@app.get("/paquetes/assigned")
def get_assigned(db=Depends(get_db), agente=Depends(get_current_agente)):
    # Para ejemplo, devolvemos paquetes pendientes
    paquetes = db.query(Paquete).filter_by(estado="pendiente").all()
    result = [{"id": p.id, "package_id": p.package_id, "direccion": p.direccion, "destinatario": p.destinatario} for p in paquetes]
    return result

@app.post("/entrega/complete")
async def complete_delivery(
    paquete_id: int = Form(...),
    gps_lat: float = Form(...),
    gps_lng: float = Form(...),
    notas: str = Form(None),
    foto: UploadFile = File(...),
    db=Depends(get_db),
    agente=Depends(get_current_agente),
):
    paquete = db.query(Paquete).filter_by(id=paquete_id).first()
    if not paquete:
        raise HTTPException(404, "Paquete no encontrado")

    # Guardar foto
    filename = f"{paquete.package_id}_{int(datetime.utcnow().timestamp())}_{foto.filename}"
    dest = os.path.join(UPLOAD_DIR, filename)
    with open(dest, "wb") as buffer:
        shutil.copyfileobj(foto.file, buffer)

    entrega = Entrega(paquete_id=paquete.id, agente_id=agente.id,
                      foto_path=dest, gps_lat=gps_lat, gps_lng=gps_lng)
    db.add(entrega)
    paquete.estado = "entregado"
    db.commit()
    return {"msg": "Entrega registrada", "entrega_id": entrega.id}