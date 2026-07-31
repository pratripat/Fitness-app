import mongoose from 'mongoose';

export async function connectDb(uri = process.env.MONGODB_URI || 'mongodb://127.0.0.1:27017/fittrack_ai') {
  await mongoose.connect(uri, { serverSelectionTimeoutMS: 5000 });
  return mongoose.connection;
}

export async function disconnectDb() {
  await mongoose.disconnect();
}
